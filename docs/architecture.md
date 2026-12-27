# Architecture

```
 phone / desktop / web app ─┐
                            ├─ protocol v1 over Bluetooth LE ─> dongle ─ USB ─> host
 AI agent ─ MCP ─ app or ───┘                              │
    │         doppio-mcp                                   │
    └──────── MCP over Wi-Fi (optional) ───────────────────┘
```

- **The protocol is the contract.** `protocol/PROTOCOL.md` defines it, and
  `protocol/vectors.json` holds byte-exact examples built independently of every implementation.
- **Logic is separate from hardware.** In the app, `lib/core` has no Flutter or Bluetooth code,
  `lib/device` talks to a dongle through the small `DongleLink` interface, and `lib/ui` draws.
- **The simulated dongle speaks real frames**, so the app and agents exercise the same path
  they will use with hardware.
- **Firmware decisions are tested on a PC.** `firmware/core` has the protocol, profiles, macros, button
  timing and MCP server, with no hardware code. `firmware/dongle` only drives the chip.
- **Profiles compile on the phone** to a compact binary form. The firmware can refuse interface kinds it does not know. New USB classes add a kind, not a redesign.
- **Macros run on the dongle.** The agent tools use them too, so an agent's key presses are
  released even if the network drops halfway.

## Bluetooth trust

A phone is trusted only if it paired while the PAIR window was open. The firmware remembers each
phone's address and its encryption key, so copying the address is not enough. Anyone else is
disconnected and their pairing is deleted. Commands from an untrusted link are never read.

## Agent safety

- The server on the dongle is off until the app turns it on. Its key stays the same until it is turned
  off, so agents reconnect after a power cut. Web pages cannot reach it: requests with an `Origin` are refused.

- The in-app server starts only when asked, creates a new random key each time, checks it on
  every request, and stops with the connection.
- The connection is plain HTTP on the local network. Someone able to capture traffic on that
  network could read the key. Use a network you trust.
- Actions run one at a time. `release_all` skips the queue.
