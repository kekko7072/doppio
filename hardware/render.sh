#!/usr/bin/env bash
# Picture of the assembled board, for the README and the website.
set -euo pipefail
cd "$(dirname "$0")"
kicad-cli pcb render --quality high --use-board-stackup-colors --perspective --background transparent \
  --rotate "-42,0,22" --zoom 0.88 -w 1600 -h 880 -o render.png kicad/D1001.kicad_pcb
