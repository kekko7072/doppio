"""Generate the Doppio One PCB from design.py. Run with KiCad's bundled Python.

  gen_board.py place   -> places parts and writes a Specctra .dsn for the autorouter
  gen_board.py finish  -> imports the routed .ses, pours ground, saves the board
"""
import os
import re
import sys
from pathlib import Path

import pcbnew as pn

from design import ANTENNA_BOTTOM, BOARD, PARTS

HERE = Path(__file__).resolve().parent.parent
PCB, WORK = HERE / "kicad" / "doppio-one.kicad_pcb", HERE / "build"
FP = Path(os.environ.get("KICAD_FOOTPRINT_DIR",
                         "/Applications/KiCad/KiCad.app/Contents/SharedSupport/footprints"))
mm, L = pn.FromMM, BOARD


# Names KiCad gives to deliberately unconnected pins, taken from the schematic netlist.
NETLIST = WORK / "doppio-one.net"
UNUSED = {(m[2], m[3]): m[1] for m in re.finditer(
    r'\(name "(unconnected-[^"]+)"\).*?\(ref "([^"]+)"\)\s*\(pin "([^"]+)"\)',
    NETLIST.read_text(), re.S)}


# Tracks laid by hand before autorouting: (net, layer, width, points).
FIXED = [
    # 3.3 V backbone from the regulator to the module and its decoupling.
    ("+3V3", pn.F_Cu, 0.6, [(95.25, 117.6), (93.6, 117.6)]),
    ("+3V3", pn.B_Cu, 0.6, [(93.6, 117.6), (93.6, 104.4), (89.79, 100.6)]),
    ("+3V3", pn.F_Cu, 0.4, [(89.79, 100.6), (89.79, 99.025), (88.6, 99.025), (88.6, 97.375),
                            (89.6, 97.375), (89.6, 96.01), (91.25, 96.01)]),
    ("+3V3", pn.F_Cu, 0.3, [(89.79, 100.6), (89.79, 103.175), (88.6, 103.175)]),
    # Reset line, tucked behind the decoupling column.
    ("EN", pn.F_Cu, 0.2, [(91.25, 97.28), (92.9, 97.28)]),
    ("EN", pn.B_Cu, 0.2, [(92.9, 97.28), (90.6, 97.28), (89.195, 98.685), (89.195, 104.9),
                          (89.79, 105.5)]),
    ("EN", pn.F_Cu, 0.2, [(89.79, 105.5), (88.6, 105.5)]),
    ("EN", pn.F_Cu, 0.2, [(88.6, 104.825), (88.6, 106.575)]),
    # Short ground drops for the decoupling capacitors.
    ("GND", pn.F_Cu, 0.4, [(88.6, 95.825), (88.6, 94.5)]),
    ("GND", pn.F_Cu, 0.4, [(88.6, 100.575), (88.6, 101.75)]),
]
VIAS = [("+3V3", 93.6, 117.6), ("+3V3", 89.79, 100.6), ("EN", 92.9, 97.28),
        ("EN", 89.79, 105.5), ("GND", 88.6, 94.5), ("GND", 88.6, 101.75)]


def vec(x, y):
    return pn.VECTOR2I(mm(x), mm(y))


def pour(b, layer):
    """Ground pour over the whole board except the antenna area."""
    z, m = pn.ZONE(b), 0.4
    z.SetLayer(layer); z.SetNet(b.FindNet("GND"))
    z.SetLocalClearance(mm(0.2)); z.SetMinThickness(mm(0.2))
    z.SetThermalReliefGap(mm(0.25)); z.SetThermalReliefSpokeWidth(mm(0.3))
    z.SetIslandRemovalMode(pn.ISLAND_REMOVAL_MODE_ALWAYS)
    o = z.Outline(); o.NewOutline()
    for x, y in [(L[0] + m, ANTENNA_BOTTOM + .1), (L[2] - m, ANTENNA_BOTTOM + .1),
                 (L[2] - m, L[3] - m), (L[0] + m, L[3] - m)]:
        o.Append(mm(x), mm(y))
    b.Add(z)


def place():
    b = pn.NewBoard(str(PCB))
    ds = b.GetDesignSettings()
    # Comfortably inside JLCPCB's standard two-layer capability.
    ds.m_TrackMinWidth, ds.m_MinClearance = mm(0.15), mm(0.15)
    ds.m_ViasMinSize, ds.m_MinThroughDrill = mm(0.5), mm(0.2)
    ds.m_CopperEdgeClearance = mm(0.3)
    nc = ds.m_NetSettings.GetDefaultNetclass()
    nc.SetClearance(mm(0.15)); nc.SetTrackWidth(mm(0.2))
    nc.SetViaDiameter(mm(0.6)); nc.SetViaDrill(mm(0.3))
    power = pn.NETCLASS("Power")
    power.SetClearance(mm(0.15)); power.SetTrackWidth(mm(0.4))
    power.SetViaDiameter(mm(0.6)); power.SetViaDrill(mm(0.3))
    ds.m_NetSettings.SetNetclass("Power", power)
    for name in ("VBUS", "+3V3"):
        ds.m_NetSettings.SetNetclassPatternAssignment(name, "Power")
    nets = {}
    for name in sorted({n for p in PARTS.values() for n in p[5].values()}):
        nets[name] = pn.NETINFO_ITEM(b, name)
        b.Add(nets[name])
    for ref, (_, value, fpid, lcsc, mpn, pinmap, _, (x, y, rot)) in PARTS.items():
        lib, name = fpid.split(":")
        f = pn.FootprintLoad(str(FP / f"{lib}.pretty"), name)
        f.SetFPID(pn.LIB_ID(lib, name))
        f.SetReference(ref); f.SetValue(value); f.SetPosition(vec(x, y))
        f.SetOrientationDegrees(rot)
        f.Reference().SetVisible(False)  # too dense for readable designators
        for k, v in (("LCSC", lcsc), ("MPN", mpn)):
            f.SetField(k, v); f.GetField(k).SetVisible(False)
        if not lcsc:
            f.SetAttributes(f.GetAttributes() | pn.FP_EXCLUDE_FROM_BOM | pn.FP_EXCLUDE_FROM_POS_FILES)
        for p in f.Pads():
            num = p.GetNumber()
            if num in pinmap:
                p.SetNet(nets[pinmap[num]])
            elif (ref, num) in UNUSED:
                name = UNUSED[ref, num]
                nets[name] = pn.NETINFO_ITEM(b, name); b.Add(nets[name]); p.SetNet(nets[name])
        b.Add(f)
    pts = [(L[0], L[1]), (L[2], L[1]), (L[2], L[3]), (L[0], L[3])]
    for a, c in zip(pts, pts[1:] + pts[:1]):
        s = pn.PCB_SHAPE(b); s.SetShape(pn.SHAPE_T_SEGMENT); s.SetLayer(pn.Edge_Cuts)
        s.SetWidth(mm(0.1)); s.SetStart(vec(*a)); s.SetEnd(vec(*c)); b.Add(s)
    for text, x, y, size, layer in [("DOPPIO ONE rev A", 100, 109, 1.3, pn.B_SilkS),
                                    ("doppio.vezz.io", 100, 111.5, 1.0, pn.B_SilkS),
                                    ("PAIR", 107.4, 121.0, 0.8, pn.F_SilkS)]:
        t = pn.PCB_TEXT(b); t.SetText(text); t.SetPosition(vec(x, y)); t.SetLayer(layer)
        t.SetTextSize(vec(size, size)); t.SetTextThickness(mm(size * 0.15))
        t.SetMirrored(layer == pn.B_SilkS); b.Add(t)
    for net, layer, width, path in FIXED:
        for a, c in zip(path, path[1:]):
            t = pn.PCB_TRACK(b); t.SetLayer(layer); t.SetWidth(mm(width)); t.SetNet(nets[net])
            t.SetStart(vec(*a)); t.SetEnd(vec(*c)); t.SetLocked(True); b.Add(t)
    for net, x, y in VIAS:
        v = pn.PCB_VIA(b); v.SetPosition(vec(x, y)); v.SetNet(nets[net])
        v.SetWidth(mm(0.6)); v.SetDrill(mm(0.3)); v.SetLocked(True); b.Add(v)
    pour(b, pn.B_Cu)
    pn.SaveBoard(str(PCB), b)
    WORK.mkdir(exist_ok=True)
    if not pn.ExportSpecctraDSN(b, str(WORK / "doppio-one.dsn")):
        sys.exit("DSN export failed")


def finish():
    b = pn.LoadBoard(str(PCB))
    if not pn.ImportSpecctraSES(b, str(WORK / "doppio-one.ses")):
        sys.exit("SES import failed")
    pour(b, pn.F_Cu)
    pn.ZONE_FILLER(b).Fill(b.Zones())
    pn.SaveBoard(str(PCB), b)


{"place": place, "finish": finish}[sys.argv[1]]()
