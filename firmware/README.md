# Firmware

| Folder | Contents | State |
| --- | --- | --- |
| [`core/`](core/) | Protocol, profiles, macros and the MCP server, with no hardware code | Tested on a PC |
| [`dongle/`](dongle/) | USB, Bluetooth, Wi-Fi, button and LED on the ESP32-S3 | Compiles. Never run on a real board |

Test the core on any computer with Rust installed:

```bash
cd core
cargo test
cargo run --example serve -- 8766 my-key   # the dongle's MCP server with a pretend USB host
```

GitHub Actions compiles `dongle/` for the board, and also with `--features emulator`. That build starts on
Espressif's emulated ESP32-S3, where a real MCP client uses its server ([`emulate.sh`](emulate.sh)). The
emulator has no USB, Bluetooth or Wi-Fi, so it proves nothing about those.

To build it yourself, install Espressif's Rust tools with [espup](https://github.com/esp-rs/espup), then
run `cargo build --release` in `dongle/`. To load it on a board, see
[docs/hardware.md](../docs/hardware.md#load-the-firmware).

Pins on the D1001: USB D- GPIO19, USB D+ GPIO20, button GPIO0 (active low),
status LED GPIO21 (active high), debug UART on TXD0/RXD0.
