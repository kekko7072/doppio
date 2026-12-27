# Changelog

Versions follow [Semantic Versioning](https://semver.org). Nothing here has been tested on real hardware yet.

## Unreleased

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
