//! Doppio on the D1001 board. Decisions live in `doppio-core`; this crate only drives the chip.
#![allow(unexpected_cfgs)] // from the esp_app_desc macro
#[cfg(feature = "emulator")]
mod emulator;
#[cfg(not(feature = "emulator"))]
mod agent;
#[cfg(not(feature = "emulator"))]
mod ble;
#[cfg(not(feature = "emulator"))]
mod dongle;
#[cfg(not(feature = "emulator"))]
mod usb;

esp_idf_svc::sys::esp_app_desc!();

fn main() -> anyhow::Result<()> {
    esp_idf_svc::sys::link_patches();
    esp_idf_svc::log::EspLogger::initialize_default();
    log::info!("Doppio {}", env!("CARGO_PKG_VERSION"));
    #[cfg(feature = "emulator")]
    return emulator::run();
    #[cfg(not(feature = "emulator"))]
    dongle::run()
}
