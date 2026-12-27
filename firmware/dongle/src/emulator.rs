//! The dongle's MCP server on an emulated ESP32-S3, with a pretend USB host behind it.
use doppio_core::{http, mcp::Mcp, sim::SimHost};
use esp_idf_svc::eth::{BlockingEth, EspEth, EthConfiguration, EthDriver};
use esp_idf_svc::{eventloop::EspSystemEventLoop, hal::peripherals::Peripherals};
use std::net::TcpListener;
use std::sync::{Arc, Mutex};

pub fn run() -> anyhow::Result<()> {
    let sysloop = EspSystemEventLoop::take()?;
    let mac = Peripherals::take()?.mac;
    let driver = EthDriver::new_openeth(mac, &EthConfiguration::new(), sysloop.clone())?;
    let mut eth = BlockingEth::wrap(EspEth::wrap(driver)?, sysloop)?;
    eth.start()?;
    eth.wait_netif_up()?;
    let listener = TcpListener::bind(("0.0.0.0", doppio_core::agent::PORT))?;
    log::info!("Emulator ready");
    let key = Arc::new(Mutex::new("emulator".to_string()));
    http::serve(listener, key, Arc::new(Mcp::new(SimHost::default())));
    Ok(())
}
