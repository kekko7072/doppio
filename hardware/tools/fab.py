"""Export what a board maker needs into order/: Gerber/drill zip, BOM and placement (CPL)."""
import csv
import io
import shutil
import subprocess
import sys
import zipfile
from collections import defaultdict
from pathlib import Path

from design import JLCPCB_FIX, PARTS

ROOT = Path(__file__).resolve().parent.parent
PCB, OUT, TMP = ROOT / "kicad/D1001.kicad_pcb", ROOT / "order", ROOT / "build/gerber"

# Unit prices (USD, small quantity) read from JLCPCB stock data on 2026-12-27.
PRICES = {"C2913206": 4.6974, "C2988371": 0.4216, "C82942": 0.054, "C720521": 0.1097, "C8598": 0.0236,
          "C2827654": 0.045,
          "C318884": 0.0207, "C2286": 0.0077, "C23186": 0.0015, "C25804": 0.0052,
          "C21190": 0.002, "C96446": 0.0484, "C59461": 0.0314, "C14663": 0.0141,
          "C15849": 0.0152}


def kicad(*args):
    r = subprocess.run(["kicad-cli", *map(str, args)], capture_output=True, text=True)
    if r.returncode:
        sys.exit(r.stdout + r.stderr)


def main():
    shutil.rmtree(TMP, ignore_errors=True)
    TMP.mkdir(parents=True)
    OUT.mkdir(exist_ok=True)
    kicad("pcb", "export", "gerbers", "--no-protel-ext", "--subtract-soldermask", "-l",
          "F.Cu,B.Cu,F.Paste,F.SilkS,B.SilkS,F.Mask,B.Mask,Edge.Cuts", "-o", f"{TMP}/", PCB)
    kicad("pcb", "export", "drill", "--excellon-separate-th", "-o", f"{TMP}/", PCB)
    kicad("pcb", "export", "pos", "--format", "csv", "--units", "mm", "--side", "front",
          "-o", TMP / "pos.csv", PCB)
    with zipfile.ZipFile(OUT / "gerbers.zip", "w", zipfile.ZIP_DEFLATED) as z:
        for f in sorted(TMP.iterdir()):
            if f.suffix in (".gbr", ".drl"):
                z.write(f, f.name)

    fitted = {r: p for r, p in PARTS.items() if p[3]}
    rows = list(csv.DictReader(io.StringIO((TMP / "pos.csv").read_text())))
    rows = [r for r in rows if r["Ref"] in fitted]
    if {r["Ref"] for r in rows} != set(fitted):
        sys.exit("placement file does not cover every fitted part")
    with open(OUT / "cpl.csv", "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["Designator", "Mid X", "Mid Y", "Layer", "Rotation"])
        for r in rows:
            dx, dy, turn = JLCPCB_FIX.get(r["Ref"], (0, 0, 0))
            w.writerow([r["Ref"], f"{float(r['PosX']) + dx:.3f}mm", f"{float(r['PosY']) - dy:.3f}mm", "Top",
                        f"{(float(r['Rot']) + turn) % 360:g}"])

    groups = defaultdict(list)
    for ref, p in fitted.items():
        groups[(p[1], p[2].split(":")[1], p[3], p[4])].append(ref)
    with open(OUT / "bom.csv", "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["Comment", "Designator", "Footprint", "LCSC Part #", "Manufacturer Part"])
        for (value, fp, lcsc, mpn), refs in groups.items():
            w.writerow([value, ",".join(refs), fp, lcsc, mpn])
    cost = sum(PRICES[p[3]] for p in fitted.values())
    print(f"{len(fitted)} parts, {len(groups)} lines, parts cost ${cost:.2f} per board")


main()
