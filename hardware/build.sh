#!/usr/bin/env bash
# Regenerate the whole board from tools/design.py and stop on any rule violation.
# Needs KiCad 10 and freerouting 2.2.x. Override the paths below if yours differ.
set -euo pipefail
cd "$(dirname "$0")"
: "${KICAD_PYTHON:=/Applications/KiCad/KiCad.app/Contents/Frameworks/Python.framework/Versions/Current/bin/python3}"
: "${FREEROUTING_JAR:?set FREEROUTING_JAR to the freerouting .jar (github.com/freerouting/freerouting)}"
: "${JAVA:=java}"   # freerouting 2.2 needs Java 25 or newer
mkdir -p build
python3 tools/gen_schematic.py
kicad-cli sch erc --severity-all --exit-code-violations -o build/erc.rpt kicad/doppio-one.kicad_sch
kicad-cli sch export netlist -o build/doppio-one.net kicad/doppio-one.kicad_sch
"$KICAD_PYTHON" tools/gen_board.py place
"$JAVA" -Djava.awt.headless=true -jar "$FREEROUTING_JAR" --gui.enabled=false -mp 60 \
  -de build/doppio-one.dsn -do build/doppio-one.ses
"$KICAD_PYTHON" tools/gen_board.py finish
kicad-cli pcb drc --schematic-parity --severity-error --exit-code-violations \
  -o build/drc.rpt kicad/doppio-one.kicad_pcb
python3 tools/fab.py
