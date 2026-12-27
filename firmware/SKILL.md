---
name: doppio-firmware
description: Change, test, emulate, build or flash the Doppio dongle firmware in Rust. Use for any work in firmware/.
---

# Doppio firmware

## Where things are

- `core/`: all decisions (protocol, profiles, macros, MCP server). No hardware code, no `unsafe`.
- `dongle/`: thin glue to USB, Bluetooth, Wi-Fi, button and LED on the ESP32-S3.

If something can be decided without hardware, it belongs in `core`, with a test.

## Check before finishing

```bash
cd core && cargo test
cargo run --example serve -- 8766 my-key       # the dongle's MCP server with a pretend USB host
```

GitHub Actions compiles `dongle/` and starts it in Espressif's emulator. The emulator has no USB,
Bluetooth or Wi-Fi radio, so those are only proven on a board.

## Rules

- Protocol changes start in `../protocol/PROTOCOL.md` and `vectors.json`.
- Input from the app, the host and the network is hostile. Check lengths. Never panic.
- When a link drops, a profile changes or a macro stops, everything is released.
- Report what ran on a PC, in the emulator and on a board separately.

## Load it on a board

Follow "Load the firmware" in `../docs/hardware.md`. To make the image from a local build, use
`image.sh`. `emulate.sh` runs a build made with `--features emulator`.
