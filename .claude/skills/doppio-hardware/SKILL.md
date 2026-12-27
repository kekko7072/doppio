---
name: doppio-hardware
description: Change, check and order the Doppio D1001 circuit board. Use for any edit to parts, connections, layout or JLCPCB files in hardware/, for cost questions about the board, and before placing an order.
---

# Doppio hardware

Goal: the simplest, cheapest board that still works reliably. Question every added part.

## Rules

1. `hardware/tools/design.py` is the only source. Never hand-edit files in `hardware/kicad/` or
   `hardware/jlcpcb/`: they are generated and will be overwritten.
2. Prefer parts JLCPCB marks Basic. Each distinct Extended part adds a setup fee to every order.
   Check live stock and price before choosing, and update `PRICES` in `fab.py`.
3. Keep the pre-certified module. No copper, parts or tracks above `ANTENNA_BOTTOM`.
4. Keep ESD protection on USB: people hot-plug this device all day.
5. Use KiCad's own footprints. Compare a new part's datasheet drawing with its footprint and pin
   numbers before trusting it.

## Workflow

1. Edit `design.py`. Tracks that must be exact go in `FIXED` and `VIAS` in `gen_board.py`.
2. Run `hardware/build.sh`. It must finish with no errors.
3. Render both sides and look at them:
   `kicad-cli pcb render --side top -o /tmp/top.png hardware/kicad/D1001.kicad_pcb`
4. If the router leaves a gap, first ask whether the part is needed, then move it closer to what
   it connects to, then lay that track by hand.
5. Update pins in `firmware/README.md` and the part table in `docs/hardware.md`.

## Before ordering

- Stock exists for every line of `bom.csv`.
- Rotations look right in JLCPCB's preview, above all U1, U2, U3, J1, J2 and D1 to D3. Put corrections in `JLCPCB_FIX`.
- The person paying has seen the final total and said yes. Never submit payment for them.

Passing the checks does not prove the board works. Say "untested" until one has been measured.
