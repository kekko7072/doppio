# Firmware

| Folder | Contents | State |
| --- | --- | --- |
| [`core/`](core/) | Protocol, profiles, macros and the MCP server, with no hardware code | Tested on a PC |
| `dongle/` | USB, Bluetooth, Wi-Fi, button and LED on the ESP32-S3 | Not written yet |

Test the core on any computer with Rust installed:

```bash
cd core
cargo test
cargo run --example serve -- 8766 my-key   # the dongle's MCP server with a pretend USB host
```

Pins on the D1001: USB D- GPIO19, USB D+ GPIO20, button GPIO0 (active low),
status LED GPIO21 (active high), debug UART on TXD0/RXD0.
