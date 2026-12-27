---
name: doppio-order
description: Help someone order assembled Doppio D1001 boards from JLCPCB for themselves. Use when a person wants to buy, order, get a price for, or have a Doppio made.
---

# Order a Doppio

There is no shop. Anyone can have the board made from the public files, for noncommercial use.

## Say this first

- Nobody has built or tested a D1001 yet. The first boards may not work, and the firmware is unfinished.
- Selling boards needs permission: see `COMMERCIAL.md`.
- JLCPCB quoted $116.14 for 5 assembled boards on 27 December 2026, before shipping and tax. Get a fresh price.

## Steps

1. Get `gerbers.zip`, `bom.csv` and `cpl.csv` from `hardware/jlcpcb/` in
   https://github.com/kekko7072/doppio.
2. The person signs in at jlcpcb.com. Never ask for or type their password.
3. Upload `gerbers.zip`. Choose 5 boards and **blue**. Leave the rest at default.
4. Turn on PCB Assembly: **Standard**, top side, 5 boards. Economic cannot fit J1, J2 and U1.
5. Upload `bom.csv` and `cpl.csv`. All 15 lines must match and be ticked. J1, J2 and U1 may be
   unticked at first: tick them. If a part is out of stock, stop and tell the person. Do not swap it silently.
6. In Component Placements, choose 2D. Check that U1 stays inside the board outline with its antenna
   on the empty long edge, both plugs point outwards, and the pin 1 marks of U1, U2 and U3 meet the
   white triangles.
7. Show the person the full total with shipping and tax. Continue only after they say yes to it.
   They accept the terms and pay themselves.

JLCPCB reviews J1 and J2 after the order and may ask for an extra fee by email.
When the boards arrive, follow "Before plugging one into a computer" in `docs/hardware.md`.
