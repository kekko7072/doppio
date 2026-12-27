# Doppio BLE protocol, version 1

This file is the single source of truth for the firmware and the app. Byte-exact
examples live in [`vectors.json`](vectors.json); every implementation must pass them.

Status: implemented in the app, its simulated dongle and the firmware. The firmware's Bluetooth part
has not run on a real board yet.

## Transport

| Item | UUID | Properties |
| --- | --- | --- |
| Service | `d0bb1000-5e2a-4c8e-9d1f-7a3b6c4e2f10` | primary, advertised |
| Command | `d0bb1001-5e2a-4c8e-9d1f-7a3b6c4e2f10` | write, write without response, encrypted |
| Event | `d0bb1002-5e2a-4c8e-9d1f-7a3b6c4e2f10` | read, notify, encrypted |

The Event characteristic is readable (it returns one byte, the protocol version) so that
iOS can trigger pairing with an encrypted read.

### Pairing

- LE Secure Connections with bonding. Legacy pairing is refused.
- The dongle accepts a new bond only within 60 seconds of a short press of its button.
- Holding the button for 5 seconds erases every bond, the Wi-Fi settings and the agent key.
- The dongle has no display, so it uses "Just Works" association. The button press stops
  strangers from pairing at will, but does not protect against an active
  man-in-the-middle present during that 60-second window.
- One central at a time. When the link drops, the dongle stops any macro and sends every
  neutral report at once.

### Fragments

A frame is split into fragments that fit the ATT MTU (`MTU - 3` bytes each). Every
fragment starts with one header byte:

| Bit | Meaning |
| --- | --- |
| 7 | first fragment of a frame |
| 6 | last fragment of a frame |
| 5..0 | counter, starts at 0 and wraps at 64 |

A gap in the counter or a frame above the maximum size discards the partial frame.

## Frames

All integers are little-endian.

| Offset | Size | Field |
| --- | --- | --- |
| 0 | 1 | type |
| 1 | 1 | sequence number, chosen by the app; 0 in events |
| 2 | 2 | payload length, at most 32768 |
| 4 | n | payload |

### Commands (app to dongle)

| Type | Name | Payload | Response data |
| --- | --- | --- | --- |
| `0x01` | HELLO | none | protocol u8, firmware major u8, minor u8, patch u8, macro slots u8 |
| `0x02` | PROFILE_SET | binary profile | none |
| `0x03` | INPUT | interface u8, report bytes | no response; failures raise ERROR |
| `0x04` | RELEASE_ALL | none | none |
| `0x05` | MACRO_SET | slot u8, step count u16, steps | none |
| `0x06` | MACRO_PLAY | slot u8, repeat u16 (0 = until stopped) | none |
| `0x07` | MACRO_STOP | none | none |
| `0x08` | STATUS_GET | none | same as the STATUS event |
| `0x09` | AGENT_SET | see below | none |
| `0x0A` | AGENT_GET | none | see below |

A macro step is: delay before sending in microseconds u32, interface u8, report length u8,
report bytes. Macros run on the dongle's own timer, so radio latency does not affect timing.

PROFILE_SET validates first. If the profile is invalid the current one stays active. If it is
valid the dongle stops macros, sends neutral reports, detaches from USB, then attaches again
with the new descriptors.

### Agent server on the dongle

The dongle can run an MCP server on the local Wi-Fi network, so an agent can use it without the phone.
It is off until the app turns it on. A dongle without this feature answers UNSUPPORTED.

AGENT_SET payload: `0` turns it off and erases the network and the key. `1` turns it on with the
stored network. `1`, Wi-Fi name, password (each length u8 + UTF-8) stores the network first; the name
has 1 to 32 bytes, the password 8 to 63, or 0 for an open network.

AGENT_GET response: state u8 (0 off, 1 connecting, 2 ready, 3 failed), IPv4 address 4 bytes, port u16,
key (length u8 + ASCII). The app asks again while the state is 1. The server answers at
`http://<address>:<port>/mcp` with `Authorization: Bearer <key>`. A new key is made each time the
server is turned on after having been off.

### Messages from the dongle

| Type | Name | Payload |
| --- | --- | --- |
| `0x80` | RESPONSE | status u8, response data; echoes the command's sequence number |
| `0x90` | STATUS | USB state u8, profile loaded u8, playing macro slot u8 (`0xFF` = none) |
| `0x91` | REPORT_SENT | dongle time in microseconds u32, interface u8, report |
| `0x92` | HOST_REPORT | dongle time in microseconds u32, interface u8, report |
| `0x93` | ERROR | status u8 |

The dongle drops REPORT_SENT and HOST_REPORT messages when the radio cannot keep up. Input is never dropped.

USB states: 0 detached, 1 attached, 2 configured, 3 suspended.

### Status codes

0 OK, 1 BAD_FRAME, 2 UNSUPPORTED, 3 BAD_PROFILE, 4 TOO_MANY_ENDPOINTS, 5 NO_PROFILE,
6 BAD_REPORT, 7 BAD_MACRO, 8 BUSY, 9 USB_NOT_READY.

## Binary profile

The app compiles the JSON profile to this form, which is smaller and faster to send.

| Field | Size |
| --- | --- |
| format version (1) | u8 |
| VID, PID, device release | u16 each |
| manufacturer, product, serial | length u8 + UTF-8, three times |
| interface count | u8 |
| interfaces | see below |

Each interface starts with kind u8 and body length u16, so a reader can recognise and refuse
kinds it does not support. Kind 1 is HID:

| Field | Size |
| --- | --- |
| boot protocol (0 none, 1 keyboard, 2 mouse) | u8 |
| flags (bit 0: has OUT endpoint) | u8 |
| poll interval, ms | u8 |
| max packet size | u8 |
| report descriptor | length u16 + bytes |
| neutral reports | count u8, then length u8 + bytes each |

Kind 2 is a serial port (USB CDC). Its body is empty, and it must be the profile's only interface.
INPUT and HOST_REPORT then carry 1 to 64 bytes of any kind, in order. There is nothing to release.

Kinds 3 (mass storage), 4 (MIDI), 5 (audio) and 6 (video) are reserved.

## Profile limits

Both sides enforce these limits, taken from the ESP32-S3 USB controller:

- at most 4 IN endpoints besides endpoint 0, and at most 6 extra endpoints in total
- HID reports of at most 64 bytes including the report ID, and no larger than the packet size
- each report descriptor at most 1024 bytes, well formed, with balanced collections
- each string at most 63 UTF-8 bytes
- a neutral report for every input report, with exactly the declared length
