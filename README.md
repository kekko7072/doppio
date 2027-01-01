# Doppio by vezz.io

**The Universal USB.** Plug a small dongle into any computer, console or machine, and
your phone becomes its keyboard, trackpad, gamepad or GPS receiver. Or let your AI agent drive it over MCP.

![Computer render of the assembled Doppio D1001 board](hardware/render.png)

Website and browser demo: [doppio.vezz.io](https://doppio.vezz.io)

> Doppio was born abroad over Christmas, fixing the settings of a machine for a company,
> with half the parts missing and no USB keyboard in sight. My Bluetooth keyboard was no help:
> the machine only understood USB. My phone was right there.

## Status

| Part | State |
| --- | --- |
| Protocol, profiles | Specified, with shared test vectors |
| App (iOS, Android, macOS, Windows, Linux, web) | Works against a simulated dongle |
| MCP server (in the app and as a command) | Works against a simulated dongle |
| Board, model D1001 | Designed, passes electrical and layout checks, **not yet manufactured** |
| Firmware (Rust) | Compiles for the board. Its logic is tested on a PC, and its MCP server on an emulated ESP32-S3. USB, Bluetooth and Wi-Fi have **never run on a real board** |

## What makes it different

- **Devices are data.** Keyboard, mouse, gamepad and GPS are JSON profiles. Add your own with a
  HID report descriptor, VID, PID and strings.
- **Repeatable input.** Record a sequence and play it back. Playback is designed to run on
  the dongle, so Bluetooth delays do not change the timing.
- **You see the traffic.** Every report sent, and every report the host sends back, such as
  the Caps Lock light.
- **Agents can use it.** Start the MCP server in the app and hand the address and key to
  Claude or any other MCP client. No cloud involved.

```
App or AI agent  --Bluetooth LE-->  Doppio (ESP32-S3)  --USB-->  any host
```

## Try it now, without hardware

In a browser: [doppio.vezz.io/app](https://doppio.vezz.io/app/), then "Try without hardware".

Ready-made builds for Android, Linux, macOS and Windows are on the
[releases page](https://github.com/kekko7072/doppio/releases).

From source, with [Flutter](https://docs.flutter.dev/get-started/install) installed:

```bash
cd app
flutter run
```

### Connect an AI agent

In the phone or desktop app, connect to a dongle (or the simulated one), open **Agent**, and
tap **Start MCP server**. If its port is in use, the app asks for another. It then shows the address,
the access key, and a ready-made command:

```bash
claude mcp add --transport http doppio http://192.168.1.20:8765/mcp --header "Authorization: Bearer YOUR_KEY"
```

Without the app, [`mcp/`](mcp/) runs the same tools as a local command.

## Get a Doppio

There will be two ways. Only the second is open today.

| | For | Status |
| --- | --- | --- |
| **Ready-made** | People who just want to use it: buy one finished Doppio | Planned, once the first boards are built and tested |
| **Build it** | Makers: have a board maker produce it from the public files | Open now, at your own risk |

### Get one made

The files in [`hardware/order/`](hardware/order/) are ready for a board maker,
who solders everything. **No board has been built and tested yet**, so the first ones are at your own risk.

**JLCPCB** (what the files are prepared for):

1. Open [jlcpcb.com](https://jlcpcb.com), choose **Order Now** and upload `gerbers.zip`.
2. Choose 5 boards and the colour **blue**. Leave everything else as it is.
3. Turn on **PCB Assembly**: Standard, top side, 5 boards.
4. Upload `bom.csv` and `cpl.csv`. Tick every line: J1, J2 and U1 may start unticked.
5. In the preview, check that both plugs point outwards and U1 stays inside the board.
6. Choose "Development Board" as the product description, then check out.

On 27 December 2026 this was quoted at $115.23 for 5 boards, plus shipping and tax. The parts are
about $5.55 of each board; most of the rest is fixed set-up cost.

A shared project page on PCBWay, to order without uploading files, is planned after the first tested boards.

**Another maker** (PCBWay, Seeed Fusion, Elecrow, a local shop): send the same three files and ask for
"2 layers, 1.6 mm, blue, turnkey assembly, top side". `bom.csv` lists manufacturer part numbers. Ask
them to confirm the rotation of U1, U2, U3, J1 and J2 against the white marks, because makers count
rotation differently.

**Let your AI agent do it:** give it [`hardware/order/SKILL.md`](hardware/order/SKILL.md) and say
"help me order a Doppio". It stops before paying.

Details, first power-up and design notes: [docs/hardware.md](docs/hardware.md).
What happens once the first boards work: [docs/after-first-boards.md](docs/after-first-boards.md).

## Repository

| Folder | Contents |
| --- | --- |
| [`app/`](app/) | Flutter app, with the simulated dongle and in-app MCP server |
| [`mcp/`](mcp/) | MCP server as a command, for desktop agents and automated tests |
| [`protocol/`](protocol/PROTOCOL.md) | Bluetooth protocol, the single source of truth |
| [`profiles/`](profiles/) | Device profiles and their schema |
| [`hardware/`](hardware/) | KiCad board, generated from one Python file |
| [`firmware/`](firmware/) | Rust firmware for the ESP32-S3, with the MCP server inside |
| [`docs/`](docs/) | Hardware, architecture |
| [`site/`](site/) | doppio.vezz.io |
| [`brand/`](brand/) | Name, logo, colours, product look |

Every folder has a `SKILL.md` with all the steps to work on it, for people and for AI agents.

## Roadmap

1. Test the firmware on the first real boards
2. First boards tested, then store releases
3. Phone microphone as a USB microphone
4. USB storage and MIDI profiles

## Use it responsibly

Doppio is for research, development and hobby use, not for breaking into or damaging anything.
Use it only on devices you own or are explicitly allowed to control, and at your own risk.
Read the [disclaimer and acceptable use](DISCLAIMER.md) and the [code of conduct](CODE_OF_CONDUCT.md).

Pairing needs a press of the physical button, and everything is released when the link drops.

## License

Free for any noncommercial use, including changes, under the
[PolyForm Noncommercial License 1.0.0](LICENSE.md). It covers the code, the firmware and the
hardware design files. **Commercial use, including of modified versions, needs permission:**
see [COMMERCIAL.md](COMMERCIAL.md).

The source is public, but because commercial use is reserved this is "source-available",
not "open source" as the Open Source Initiative defines it.
