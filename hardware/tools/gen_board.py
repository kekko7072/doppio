"""Generate the Doppio D1001 PCB from design.py. Run with KiCad's bundled Python.

  gen_board.py place   -> places parts and writes a Specctra .dsn for the autorouter
  gen_board.py finish  -> imports the routed .ses, pours ground, saves the board
  gen_board.py models  -> only updates the 3D models on the finished board
"""
import os
import re
import sys
from pathlib import Path

import pcbnew as pn

from design import ANTENNA_BOTTOM, BOARD, CORNER, MODELS, NOTCH, PARTS

HERE = Path(__file__).resolve().parent.parent
PCB, WORK = HERE / "kicad" / "D1001.kicad_pcb", HERE / "build"
FP = Path(os.environ.get("KICAD_FOOTPRINT_DIR",
                         "/Applications/KiCad/KiCad.app/Contents/SharedSupport/footprints"))
OWN = HERE / "lib"  # footprints KiCad does not ship
mm, L = pn.FromMM, BOARD


# Names KiCad gives to deliberately unconnected pins, taken from the schematic netlist.
NETLIST = WORK / "D1001.net"
UNUSED = {(m[2], m[3]): m[1] for m in re.finditer(
    r'\(name "(unconnected-[^"]+)"\).*?\(ref "([^"]+)"\)\s*\(pin "([^"]+)"\)',
    NETLIST.read_text(), re.S)}


# Tracks laid by hand before autorouting: (net, layer, width, points).
FIXED = [
    # 5 V from the USB-C plug to its diode.
    ("VBUS_C", pn.F_Cu, 0.35, [(86.215, 100.34), (87.6, 100.34)]),
    ("VBUS_C", pn.B_Cu, 0.5, [(87.6, 100.34), (87.6, 107.0), (86.5, 108.1), (84.95, 108.1)]),
    ("VBUS_C", pn.F_Cu, 0.5, [(84.95, 108.1), (84.95, 109.3)]),
]
# Vias laid by hand. The four under the module carry its heat to the ground layer.
VIAS = [("GND", x, y) for x in (99.175, 100.825) for y in (101.725, 103.375)] + [
    ("VBUS_C", 87.6, 100.34), ("VBUS_C", 84.95, 108.1)]


MID = (L[0] + L[2]) / 2
TEXTS = [("DOPPIO", MID, 100.0, 4.2, pn.B_SilkS),
         ("THE UNIVERSAL USB", MID, 104.6, 1.4, pn.B_SilkS),
         ("doppio.vezz.io   Model D1001", MID, 107.6, 1.1, pn.B_SilkS),
         ("PAIR", 110.95, 102.6, 0.8, pn.F_SilkS)]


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


def outline(b):
    """Rounded rectangle with a notch on the left for the USB-C plug."""
    (l, t, r, d), c, (deep, top, bottom) = L, CORNER, NOTCH
    k = c * (1 - 2 ** -0.5)  # how far an arc's midpoint sits in from the corner
    lines = [((l + c, t), (r - c, t)), ((r, t + c), (r, d - c)),
             ((r - c, d), (l + c, d)), ((l, d - c), (l, bottom)), ((l, bottom), (deep, bottom)),
             ((deep, bottom), (deep, top)), ((deep, top), (l, top)), ((l, top), (l, t + c))]
    arcs = [((l, t + c), (l + k, t + k), (l + c, t)), ((r - c, t), (r - k, t + k), (r, t + c)),
            ((r, d - c), (r - k, d - k), (r - c, d)), ((l + c, d), (l + k, d - k), (l, d - c))]
    for pts in lines + arcs:
        s = pn.PCB_SHAPE(b); s.SetLayer(pn.Edge_Cuts); s.SetWidth(mm(0.1))
        if len(pts) == 3:
            s.SetShape(pn.SHAPE_T_ARC); s.SetArcGeometry(*(vec(*p) for p in pts))
        else:
            s.SetShape(pn.SHAPE_T_SEGMENT); s.SetStart(vec(*pts[0])); s.SetEnd(vec(*pts[1]))
        b.Add(s)


def dress(b):
    """Point the parts KiCad has no 3D model for at our own."""
    for ref, name in MODELS.items():
        m = pn.FP_3DMODEL()
        m.m_Filename = f"${{KIPRJMOD}}/../lib/doppio.3dshapes/{name}.wrl"
        models = b.FindFootprintByReference(ref).Models()
        models.clear(); models.append(m)


def models():
    b = pn.LoadBoard(str(PCB))
    dress(b)
    pn.SaveBoard(str(PCB), b)


def place():
    b = pn.NewBoard(str(PCB))
    ds = b.GetDesignSettings()
    # Comfortably inside JLCPCB's standard two-layer capability.
    ds.m_TrackMinWidth, ds.m_MinClearance = mm(0.15), mm(0.15)
    ds.m_ViasMinSize, ds.m_MinThroughDrill = mm(0.5), mm(0.2)
    ds.m_CopperEdgeClearance = mm(0.2)
    nc = ds.m_NetSettings.GetDefaultNetclass()
    nc.SetClearance(mm(0.15)); nc.SetTrackWidth(mm(0.2))
    nc.SetViaDiameter(mm(0.6)); nc.SetViaDrill(mm(0.3))
    power = pn.NETCLASS("Power")
    power.SetClearance(mm(0.15)); power.SetTrackWidth(mm(0.4))
    power.SetViaDiameter(mm(0.6)); power.SetViaDrill(mm(0.3))
    ds.m_NetSettings.SetNetclass("Power", power)
    for name in ("VBUS_A", "VBUS_B", "VBUS_C", "VSYS", "+3V3"):
        ds.m_NetSettings.SetNetclassPatternAssignment(name, "Power")
    nets = {}
    for name in sorted({n for p in PARTS.values() for n in p[5].values()}):
        nets[name] = pn.NETINFO_ITEM(b, name)
        b.Add(nets[name])
    for ref, (_, value, fpid, lcsc, mpn, pinmap, _, (x, y, rot)) in PARTS.items():
        lib, name = fpid.split(":")
        f = pn.FootprintLoad(str((OWN if lib == "doppio" else FP) / f"{lib}.pretty"), name)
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
                if ref[0] == "J" and pinmap[num] == "GND":  # solid ground, also holds the plug down
                    p.SetLocalZoneConnection(pn.ZONE_CONNECTION_FULL)
            elif (ref, num) in UNUSED:
                name = UNUSED[ref, num]
                nets[name] = pn.NETINFO_ITEM(b, name); b.Add(nets[name]); p.SetNet(nets[name])
        b.Add(f)
    dress(b)
    outline(b)
    for text, x, y, size, layer in TEXTS:
        t = pn.PCB_TEXT(b); t.SetText(text); t.SetPosition(vec(x, y)); t.SetLayer(layer)
        t.SetTextSize(vec(size, size)); t.SetTextThickness(mm(size * 0.16))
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
    if not pn.ExportSpecctraDSN(b, str(WORK / "D1001.dsn")):
        sys.exit("DSN export failed")


def stitch(b, pitch=2.0, margin=0.45):
    """Join the two ground pours with vias wherever both have room for one."""
    zones, gnd, n = list(b.Zones()), b.FindNet("GND"), 0
    pads = [p for f in b.GetFootprints() for p in f.Pads()]
    holes = [v.GetPosition() for v in b.GetTracks() if v.GetClass() == "PCB_VIA"]
    ring = [(0, 0)] + [(dx * margin, dy * margin) for dx in (-1, 0, 1) for dy in (-1, 0, 1)]
    y = ANTENNA_BOTTOM + 1
    while y < L[3]:
        x = L[0] + 1
        while x < L[2]:
            clear = (not any(p.HitTest(vec(x, y), mm(margin)) for p in pads)  # never in a solder pad
                     and all((vec(x, y) - h).EuclideanNorm() > mm(1) for h in holes))
            if clear and all(z.HitTestFilledArea(z.GetLayer(), vec(x + dx, y + dy)) for z in zones for dx, dy in ring):
                v = pn.PCB_VIA(b); v.SetPosition(vec(x, y)); v.SetNet(gnd)
                v.SetWidth(mm(0.6)); v.SetDrill(mm(0.3)); b.Add(v); n += 1
            x += pitch
        y += pitch
    print(f"{n} ground vias added")


def finish():
    b = pn.LoadBoard(str(PCB))
    if not pn.ImportSpecctraSES(b, str(WORK / "D1001.ses")):
        sys.exit("SES import failed")
    pour(b, pn.F_Cu)
    pn.ZONE_FILLER(b).Fill(b.Zones())
    stitch(b)
    pn.ZONE_FILLER(b).Fill(b.Zones())
    pn.SaveBoard(str(PCB), b)
    # Blue is Doppio's colour. KiCad's Python API cannot set it, so add it to the file.
    mask = '(layer "{0}.Mask" (type "{1} Solder Mask") (color "Blue") (thickness 0.01))'
    text = PCB.read_text()
    PCB.write_text(text.replace("(setup", f"""(setup
\t\t(stackup
\t\t\t{mask.format("F", "Top")}
\t\t\t(layer "F.Cu" (type "copper") (thickness 0.035))
\t\t\t(layer "dielectric 1" (type "core") (thickness 1.51) (material "FR4") (color "FR4 natural") (epsilon_r 4.5) (loss_tangent 0.02))
\t\t\t(layer "B.Cu" (type "copper") (thickness 0.035))
\t\t\t{mask.format("B", "Bottom")}
\t\t\t(copper_finish "HAL lead-free")
\t\t)""", 1))


{"place": place, "finish": finish, "models": models}[sys.argv[1]]()
