//! Wi-Fi, and the MCP server on it. Both stay off until the owner turns them on in the app.
use crate::dongle::Shared;
use doppio_core::agent::{Command, PORT, Phase, State};
use doppio_core::{http, mcp::Mcp};
use esp_idf_svc::eventloop::EspSystemEventLoop;
use esp_idf_svc::hal::modem::Modem;
use esp_idf_svc::mdns::EspMdns;
use esp_idf_svc::nvs::{EspDefaultNvsPartition, EspNvs, EspNvsPartition, NvsDefault};
use esp_idf_svc::sys;
use esp_idf_svc::wifi::{AuthMethod, BlockingWifi, ClientConfiguration, Configuration, EspWifi};
use std::net::TcpListener;
use std::sync::mpsc::{Receiver, RecvTimeoutError, Sender, channel};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

type Wifi = BlockingWifi<EspWifi<'static>>;

#[derive(Clone)]
pub struct Agent {
    commands: Sender<Command>,
    state: Arc<Mutex<State>>,
}

fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Agent {
    pub fn set(&self, command: Command) {
        let _ = self.commands.send(command);
    }
    pub fn state(&self) -> State {
        lock(&self.state).clone()
    }

    /// Starts the worker. `host` is what the MCP server controls.
    pub fn start(modem: Modem<'static>, nvs: EspDefaultNvsPartition, host: Shared) -> anyhow::Result<Self> {
        let (commands, rx) = channel();
        let state = Arc::new(Mutex::new(State::default()));
        let mut worker = Worker {
            store: EspNvs::new(nvs.clone(), "doppio", true)?,
            radio: Some((modem, nvs)),
            wifi: None,
            mdns: None,
            host: Some(host),
            key: Arc::default(),
            state: state.clone(),
        };
        std::thread::Builder::new().stack_size(8192).spawn(move || worker.run(rx))?;
        Ok(Self { commands, state })
    }
}

struct Worker {
    store: EspNvs<NvsDefault>,
    radio: Option<(Modem<'static>, EspNvsPartition<NvsDefault>)>,
    wifi: Option<Wifi>,
    mdns: Option<EspMdns>,
    host: Option<Shared>,
    /// Empty while off: the server then refuses everyone.
    key: Arc<Mutex<String>>,
    state: Arc<Mutex<State>>,
}

impl Worker {
    fn run(&mut self, rx: Receiver<Command>) {
        let mut on = self.load("key").is_some();
        loop {
            if on && !self.is_up() {
                self.set_phase(Phase::Connecting);
                match self.connect() {
                    Ok(()) => self.set_phase(Phase::Ready),
                    Err(e) => {
                        log::warn!("Wi-Fi: {e:#}");
                        self.set_phase(Phase::Failed);
                    }
                }
            }
            match rx.recv_timeout(Duration::from_secs(10)) {
                Ok(command) => {
                    on = command != Command::Off;
                    if let Err(e) = self.apply(command) {
                        log::warn!("Agent settings: {e:#}");
                    }
                }
                Err(RecvTimeoutError::Timeout) => {}
                Err(RecvTimeoutError::Disconnected) => return,
            }
        }
    }

    fn load(&self, name: &str) -> Option<String> {
        let mut buf = [0; 80];
        self.store.get_str(name, &mut buf).ok()?.map(str::to_string)
    }

    fn apply(&mut self, command: Command) -> anyhow::Result<()> {
        // Every change drops the current connection; `run` makes the new one.
        if let Some(w) = &mut self.wifi {
            let _ = w.stop();
        }
        match command {
            Command::Off => {
                // Turning it off also revokes the key.
                for name in ["key", "ssid", "password"] {
                    self.store.remove(name)?;
                }
                lock(&self.key).clear();
                *lock(&self.state) = State::default();
            }
            Command::On(network) => {
                if let Some((name, password)) = network {
                    self.store.set_str("ssid", &name)?;
                    self.store.set_str("password", &password)?;
                }
                if self.load("key").is_none() {
                    let mut random = [0u8; 16];
                    unsafe { sys::esp_fill_random(random.as_mut_ptr().cast(), random.len()) };
                    self.store.set_str("key", &doppio_core::profile::to_hex(&random))?;
                }
                self.set_phase(Phase::Connecting);
            }
        }
        Ok(())
    }

    fn set_phase(&self, phase: Phase) {
        let ip = self.wifi.as_ref().and_then(|w| w.wifi().sta_netif().get_ip_info().ok());
        *lock(&self.state) = State {
            phase,
            ip: ip.map_or([0; 4], |i| i.ip.octets()),
            key: self.load("key").unwrap_or_default(),
        };
    }

    fn is_up(&self) -> bool {
        self.wifi.as_ref().is_some_and(|w| w.is_up().unwrap_or(false))
    }

    fn connect(&mut self) -> anyhow::Result<()> {
        let ssid = self.load("ssid").ok_or_else(|| anyhow::anyhow!("no network stored"))?;
        let password = self.load("password").unwrap_or_default();
        if let Some((modem, nvs)) = self.radio.take() {
            let events = EspSystemEventLoop::take()?;
            self.wifi = Some(BlockingWifi::wrap(EspWifi::new(modem, events.clone(), Some(nvs))?, events)?);
        }
        let wifi = self.wifi.as_mut().ok_or_else(|| anyhow::anyhow!("no radio"))?;
        wifi.set_configuration(&Configuration::Client(ClientConfiguration {
            ssid: ssid.as_str().try_into().map_err(|_| anyhow::anyhow!("network name too long"))?,
            password: password.as_str().try_into().map_err(|_| anyhow::anyhow!("password too long"))?,
            auth_method: if password.is_empty() { AuthMethod::None } else { AuthMethod::WPA2Personal },
            ..Default::default()
        }))?;
        wifi.start()?;
        let _ = wifi.disconnect();
        wifi.connect()?;
        wifi.wait_netif_up()?;
        *lock(&self.key) = self.load("key").unwrap_or_default();
        self.serve()
    }

    /// Starts the MCP server the first time there is a network. It then keeps running.
    fn serve(&mut self) -> anyhow::Result<()> {
        if self.mdns.is_none() {
            let mut mdns = EspMdns::take()?;
            mdns.set_hostname("doppio")?;
            mdns.add_service(Some("Doppio"), "_http", "_tcp", PORT, &[("path", "/mcp")])?;
            self.mdns = Some(mdns);
        }
        if let Some(host) = self.host.take() {
            let listener = TcpListener::bind(("0.0.0.0", PORT))?;
            let key = self.key.clone();
            let mcp = Arc::new(Mcp::new(host));
            std::thread::Builder::new().stack_size(6144).spawn(move || http::serve(listener, key, mcp))?;
        }
        Ok(())
    }
}
