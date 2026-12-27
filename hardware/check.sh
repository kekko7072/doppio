#!/usr/bin/env bash
# Every check on the board as committed. Needs KiCad 10, Python 3 and ngspice.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
kicad-cli sch erc --severity-all --exit-code-violations -o build/erc.rpt kicad/D1001.kicad_sch
kicad-cli sch export netlist -o build/D1001.net kicad/D1001.kicad_sch
kicad-cli pcb drc --schematic-parity --severity-error --exit-code-violations \
  -o build/drc.rpt kicad/D1001.kicad_pcb
python3 test/check_pins.py build/D1001.net
python3 test/simulate.py
