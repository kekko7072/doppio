//! Puts the parts together and runs the main loop.
use crate::agent::Agent;
use crate::{ble, usb};
use doppio_core::agent::Command;
use doppio_core::button::{Button, Press};
use doppio_core::engine::{Engine, Port};
use doppio_core::mcp::{self, Host};
use doppio_core::Status;
use esp_idf_svc::hal::delay::FreeRtos;
use esp_idf_svc::hal::gpio::{PinDriver, Pull};
use esp_idf_svc::hal::peripherals::Peripherals;
use esp_idf_svc::nvs::EspDefaultNvsPartition;
use esp_idf_svc::sys;
use std::sync::mpsc::{SyncSender, sync_channel};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

pub struct Board {
    to_app: Option<SyncSender<Vec<u8>>>,
    agent: Option<Agent>,
}

impl Port for Board {
    fn now_us(&self) -> i64 {
        unsafe { sys::esp_timer_get_time() }
    }
    fn hid_ready(&mut self, face: u8) -> bool {
        usb::ready(face)
    }
    fn hid_send(&mut self, face: u8, report: &[u8]) -> bool {
        usb::send(face, report)
    }
    fn emit(&mut self, frame: Vec<u8>) {
        if let Some(tx) = &self.to_app {
            ble::emit(tx, frame);
        }
    }
    fn agent_set(&mut self, payload: &[u8]) -> Status {
        let (Some(agent), Some(command)) = (&self.agent, Command::decode(payload)) else { return Status::BadFrame };
        agent.set(command);
        Status::Ok
    }
    fn agent_get(&mut self) -> Option<Vec<u8>> {
        self.agent.as_ref().map(|a| a.state().encode())
    }
}

/// The engine, shared by the main loop and the MCP server.
#[derive(Clone)]
pub struct Shared(Arc<Mutex<Engine<Board>>>);

impl Shared {
    fn lock(&self) -> MutexGuard<'_, Engine<Board>> {
        self.0.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

impl Host<Board> for Shared {
    fn with<R>(&self, f: impl FnOnce(&mut Engine<Board>) -> R) -> R {
        f(&mut self.lock())
    }
    fn sleep_ms(&self, ms: u32) {
        FreeRtos::delay_ms(ms);
    }
}

pub fn run() -> anyhow::Result<()> {
    let p = Peripherals::take()?;
    let nvs = EspDefaultNvsPartition::take()?;
    let pair = PinDriver::input(p.pins.gpio0, Pull::Up)?;
    let mut led = PinDriver::output(p.pins.gpio21)?;

    let (host_tx, from_host) = sync_channel(32);
    usb::init(host_tx);
    let engine = Shared(Arc::new(Mutex::new(Engine::new(Board { to_app: None, agent: None }))));
    // USB first: a keyboard and mouse even if the radio has a problem.
    engine.lock().set_profile(mcp::default_profile());

    let (app_tx, from_app) = sync_channel(64);
    let to_app = ble::start(app_tx)?;
    let agent = Agent::start(p.modem, nvs, engine.clone())?;
    engine.lock().port = Board { to_app: Some(to_app), agent: Some(agent.clone()) };
    log::info!("Ready");

    let mut button = Button::default();
    let mut erased_at = i64::MIN / 2;
    loop {
        let now = unsafe { sys::esp_timer_get_time() };
        usb::poll();
        let restart = {
            let mut e = engine.lock();
            e.on_usb(usb::state());
            for (face, report) in from_host.try_iter() {
                e.on_host_report(face, &report);
            }
            for event in from_app.try_iter() {
                match event {
                    ble::Event::Frame(f) => e.on_frame(&f),
                    ble::Event::Disconnected => e.on_disconnect(),
                }
            }
            e.poll();
            e.take_restart()
        };
        if let Some(profile) = restart {
            if let Err(e) = usb::restart(profile) {
                log::error!("USB: {e}");
            }
            engine.lock().usb_restarted();
        }

        match button.poll(pair.is_low(), now) {
            Some(Press::Short) => ble::open_window(),
            Some(Press::Long) => {
                engine.lock().release_all();
                ble::forget_everyone();
                agent.set(Command::Off);
                erased_at = now;
            }
            None => {}
        }
        ble::poll();

        // Fast blinking: everything was erased. Slow blinking: ready to pair. On: app connected.
        let lit = if now - erased_at < 1_500_000 {
            now / 80_000 % 2 == 0
        } else if ble::window_open() {
            now / 400_000 % 2 == 0
        } else {
            ble::connected()
        };
        led.set_level(lit.into())?;
        FreeRtos::delay_ms(1);
    }
}

