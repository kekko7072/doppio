# Changelog

Versions follow [Semantic Versioning](https://semver.org). Nothing here has been tested on real hardware yet.

## Unreleased

### Changed
- The README, website and order guide explain two ways to get a Doppio: ready-made (planned) and built by a board maker (open now)

## 0.6.0 - 2026-12-31

The app's MCP server no longer gets stuck on a busy port. Still not tested on real hardware.

### Added
- Pick the port of the app's MCP server. If another program uses it, the app says so and suggests a free one

## 0.5.0 - 2026-12-31

Desktop packages and groundwork for the app stores. Still not tested on real hardware.

### Added
- The connect screen shows a design render of the D1001 and links to its build guide
- Releases include a Linux Snap, marked as a development build
- Android bundles can be signed with a private upload key for Google Play

### Changed
- The Windows and macOS apps are now named `Doppio.exe` and `Doppio.app`

### Fixed
- Keyboard and gamepad direction labels in the browser

## 0.4.0 - 2026-12-27

The app gets its own look and uses more of the phone. Still not tested on real hardware.

### Added
- Point with the phone: hold a button and turn the phone to move the pointer
- Steer the gamepad's left stick by tilting the phone
- Scan a QR code or barcode, check the text, then type it
- GPS: the other device sees a USB GPS receiver with the phone's position
- Serial ports in custom profiles (`"type": "serial"`)

### Changed
- App redesigned to match the website, with three tabs instead of five. Switch device from the top bar

## 0.3.0 - 2026-12-27

The first firmware for the board. It has run only on an emulated chip, without USB or Bluetooth.

### Added
- Dongle firmware: USB HID, Bluetooth with pairing confirmed by the button, status light
- MCP server on the dongle over Wi-Fi, turned on from the app, so agents work with the app closed
- Every change starts the firmware on an emulated ESP32-S3 and uses it with a real MCP client
- Ready-to-load firmware image in each release, and a list of first tests for a real board
- Brand guide in `brand/`

### Fixed
- The dongle's MCP server ran out of memory when an agent asked for its tools

## 0.2.0 - 2026-12-27

Still a preview: the app works with the simulated dongle. No board has been built, and the firmware
cannot run on one yet.

### Added
- Board model D1001: USB-A and USB-C plugs, smaller, blue
- Firmware core in Rust: protocol, profiles, macros and an MCP server, tested on a PC
- Hardware tests: pins against the datasheets, and an ngspice simulation of the power path
- A SKILL.md in every folder, and an ordering guide in the README
- Skill that helps an agent order boards for someone
- Disclaimer, acceptable use, code of conduct and security policy
- Automatic builds for Android, Linux, macOS, Windows and web
- New website header, and guides for AI agents: `skill.md` and `order.md`

### Fixed
- JLCPCB placement file: position of the module, rotation of U2 and U3

## 0.1.0 - 2026-12-27

First public preview, with a simulated dongle only.

### Added
- App for iOS, Android, macOS, Windows, Linux and web: keyboard, trackpad, gamepad, custom profiles,
  recorded sequences, message log
- MCP server in the app and as a command
- Bluetooth protocol, profile format and shared test vectors
- Website at doppio.vezz.io
