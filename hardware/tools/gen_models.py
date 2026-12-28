"""Write 3D models for the parts KiCad has none for: the module, both plugs and the button.

Sizes come from each part's datasheet. The models are for pictures and fit checks, not for making parts.
Millimetres, x right, y up (a footprint's y points down), z = 0 on the board's top surface.
"""
from math import cos, pi, sin
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "lib" / "doppio.3dshapes"
STEEL, SILVER, GOLD = (.50, .51, .53), (.56, .57, .58), (.66, .50, .20)
BLACK, WHITE, MASK, TRACE = (.05, .05, .055), (.75, .75, .73), (.05, .055, .06), (.15, .16, .17)
INK = (.22, .23, .25)


class Model:
    def __init__(self):
        self.shapes = []

    def mesh(self, colour, points, faces, shine=.2):
        c = " ".join(f"{v:.3f}" for v in colour)
        spec = " ".join(f"{min(1, v * shine * 2):.3f}" for v in colour)
        # KiCad reads VRML in units of 0.1 inch.
        pts = ", ".join(" ".join(f"{v / 2.54:.5f}" for v in p) for p in points)
        idx = ", ".join(", ".join(map(str, f)) + ", -1" for f in faces)
        self.shapes.append(
            f"Shape {{ appearance Appearance {{ material Material {{ diffuseColor {c} specularColor {spec} "
            f"ambientIntensity 0.4 shininess {shine} }} }}\n geometry IndexedFaceSet {{ solid FALSE creaseAngle 0.5 "
            f"coord Coordinate {{ point [ {pts} ] }}\n coordIndex [ {idx} ] }} }}")

    def loft(self, colour, rings, shine=.2):
        """Solid through matching outlines, closed at both ends. Outlines must be star-shaped, and
        counterclockwise seen from the last one, or the faces point inwards and render dark."""
        n = len(rings[0])
        for a, b in zip(rings, rings[1:]):
            self.mesh(colour, a + b, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], shine)
        for ring in (rings[0][::-1], rings[-1]):
            middle = tuple(sum(p[k] for p in ring) / n for k in range(3))
            self.mesh(colour, [*ring, middle], [(i, (i + 1) % n, n) for i in range(n)], shine)

    def slab(self, colour, outline, z0, z1, bevel=0.0, shine=.2):
        """Upright solid from a flat outline, with an optional bevel around the top."""
        rings = [[(x, y, z0) for x, y in outline], [(x, y, z1 - bevel) for x, y in outline]]
        if bevel:
            cx, cy = (sum(p[k] for p in outline) / len(outline) for k in (0, 1))
            hx, hy = max(p[0] for p in outline) - cx, max(p[1] for p in outline) - cy
            rings.append([(cx + (x - cx) * (1 - bevel / hx), cy + (y - cy) * (1 - bevel / hy), z1)
                          for x, y in outline])
        self.loft(colour, rings, shine)

    def box(self, colour, x0, x1, y0, y1, z0, z1, shine=.2):
        self.slab(colour, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, shine=shine)

    def shell(self, colour, outer, inner, stations, open_at=lambda i, y: False, shine=.6):
        """Sheet-metal sleeve along y. outer/inner are matching (x, z) outlines; open_at cuts windows."""
        n = len(outer)
        for y0, y1 in zip(stations, stations[1:]):
            cells = [i for i in range(n) if not open_at(i, (y0 + y1) / 2)]
            for ring, ends in ((outer, (y1, y0)), (inner, (y0, y1))):  # one faces out, one in
                pts = [(x, y, z) for y in ends for x, z in ring]
                self.mesh(colour, pts, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in cells], shine)
            for i in cells:  # the sheet's cut edges
                j = (i + 1) % n
                p = [(x, y, z) for y in (y0, y1) for x, z in (outer[i], outer[j], inner[j], inner[i])]
                self.mesh(colour, p, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 3, 7, 4), (1, 2, 6, 5)], shine)

    def save(self, name):
        OUT.mkdir(parents=True, exist_ok=True)
        (OUT / f"{name}.wrl").write_text("#VRML V2.0 utf8\n# Made by tools/gen_models.py\n" + "\n".join(self.shapes) + "\n")


def rounded(x0, x1, y0, y1, r, steps=6, top=()):
    """Rounded rectangle, counterclockwise. `top` adds points along the far edge, for windows."""
    out = []
    for cx, cy, start in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        out += [(cx + r * cos((start + 90 * k / steps) * pi / 180), cy + r * sin((start + 90 * k / steps) * pi / 180))
                for k in range(steps + 1)]
        if start == 0:
            out += [(x, y1) for x in sorted(top, reverse=True)]
    return out


def circle(x, y, r, n=40):
    return [(x + r * cos(2 * pi * k / n), y + r * sin(2 * pi * k / n)) for k in range(n)]


# Letters on a 2 x 4 grid, as strokes. Only the ones the module's name needs.
GLYPHS = {"E": ["20 00 04 24", "02 22"], "S": ["23 14 03 21 10 01"], "P": ["00 04 24 22 02"],
          "3": ["04 24 20 00", "02 22"], "2": ["04 24 22 02 00 20"], "-": ["02 22"],
          "M": ["00 04 12 24 20"], "I": ["10 14"], "N": ["00 04 20 24"], "1": ["03 14 10", "00 20"]}


def line(m, colour, a, b, width, z0, z1):
    dx, dy = b[0] - a[0], b[1] - a[1]
    k = width / 2 / (dx * dx + dy * dy) ** .5
    dx, dy = dx * k, dy * k
    m.slab(colour, [(a[0] - dx + dy, a[1] - dy - dx), (b[0] + dx + dy, b[1] + dy - dx),
                    (b[0] + dx - dy, b[1] + dy + dx), (a[0] - dx - dy, a[1] - dy + dx)], z0, z1)


def text(m, words, cx, y, size, z):
    unit, step = size / 4, size * .78
    x = cx - (len(words) * step - (step - 2 * unit)) / 2
    for ch in words:
        for stroke in GLYPHS[ch]:
            pts = [(x + int(p[0]) * unit, y + int(p[1]) * unit) for p in stroke.split()]
            for a, b in zip(pts, pts[1:]):
                line(m, INK, a, b, size * .13, z, z + .012)
        x += step


def module():
    """ESP32-S3-MINI-1, datasheet v1.7 figure 10-1: 15.4 x 20.5 x 2.4, shield 14 x 13.55."""
    m = Model()
    m.box(MASK, -7.7, 7.7, -10.25, 10.25, .03, .8)
    m.slab(SILVER, rounded(-7, 7, -9.75, 3.8, .5), .8, 2.4, bevel=.15, shine=.6)
    m.slab(INK, circle(-6, -8.75, .25), 2.4, 2.412)
    text(m, "ESP32-S3-MINI-1", 0, -3.6, 1.05, 2.4)
    # The antenna, as drawn in KiCad's footprint, under the black solder mask.
    for path in ([(-7.1, 6), (-7.1, 9.6), (-4.1, 9.6), (-4.1, 6.95), (-1.3, 6.95), (-1.3, 9.6), (1.5, 9.6),
                  (1.5, 6.95), (4.3, 6.95), (4.3, 9.6), (7.1, 9.6), (7.1, 6)], [(-5.6, 6), (-5.6, 9.6)]):
        for a, b in zip(path, path[1:]):
            line(m, TRACE, a, b, .5, .8, .815)
    m.save("ESP32-S3-MINI-1")


def usb_a():
    """XUNPU USB-212-BCW: shell 12 x 18.8 x 4.5, 3.35 of it above the board, cut away under the last 4.1."""
    m, back, tip, low, high, t = Model(), -.17, -18.97, -1.15, 3.35, .3
    windows = (-4.2, -1.8, 1.8, 4.2)
    outer = rounded(-6, 6, low, high, .6, top=windows)
    inner = rounded(-6 + t, 6 - t, low + t, high - t, .3, top=windows)

    def open_at(i, y):
        (x0, z0), (x1, z1) = outer[i], outer[(i + 1) % len(outer)]
        x, z = (x0 + x1) / 2, (z0 + z1) / 2
        if y > tip + 14.7:  # the board slides in here
            return z < 0
        return z > high - .01 and 1.8 < abs(x) < 4.2 and tip + 5.1 < y < tip + 7.1
    m.shell(STEEL, outer, inner, [tip, tip + 5.1, tip + 7.1, tip + 14.7, back], open_at)
    m.box(WHITE, -5.65, 5.65, tip + .5, tip + 14.6, .95, high - t - .02)  # the tongue, contacts facing down
    m.box(WHITE, -5.65, 5.65, tip + 14.6, back - .1, .08, high - t - .02)
    for x in (-3.5, -1, 1, 3.5):
        m.box(GOLD, x - .5, x + .5, tip + 1.2, tip + 9, .9, .95, shine=.6)
        m.box(SILVER, x - .35, x + .35, back - .3, 1.83, .02, .22, shine=.6)
    for s in (-1, 1):
        a, b = sorted((s * 5.7, s * 6))
        m.box(STEEL, a, b, -2.15, -.1, -2.55, .6, shine=.6)
    m.save("USB_A_Plug_XUNPU_USB-212-BCW")


def usb_c():
    """G-Switch GT-USB-8016A: shell 8.25 x 12 x 2.4, set 1.05 deep into the board's notch."""
    m, back, tip, low, high, t = Model(), .08, -11.92, -1.05, 1.35, .2
    outer = rounded(-4.125, 4.125, low, high, 1.19, steps=12)
    inner = rounded(-4.125 + t, 4.125 - t, low + t, high - t, .99, steps=12)
    m.shell(STEEL, outer, inner, [tip, back], shine=.6)
    ring = rounded(-4.125 + t, 4.125 - t, low + t, high - t, .99, steps=12)
    slot = rounded(-3.35, 3.35, .15 - .42, .15 + .42, .3, steps=12)
    m.shell(BLACK, ring, slot, [tip + .15, back - 6], shine=.2)
    m.loft(BLACK, [[(x, y, z) for x, z in ring] for y in (back + .02, back - 6)])
    m.box(BLACK, -.95, .95, back - 2, back + .25, high - .1, high + .02)
    for x in (3.19, 2.54, 1.89, .59, -.06, -.71, -1.36, -2.01, -2.66):
        m.box(SILVER, x - .14, x + .14, back - .1, 1.45, .02, .17, shine=.6)
    for s in (-1, 1):
        a, b = sorted((s * 3.8, s * 4.4))
        m.box(STEEL, a, b, -.4, 1.35, .02, .22, shine=.6)
        a, b = sorted((s * 4, s * 5.35))
        m.box(STEEL, a, b, -1.45, -.4, 0, .2, shine=.6)
        a, b = sorted((s * 5.1, s * 5.35))
        m.box(STEEL, a, b, -1.45, -.4, -1.3, .2, shine=.6)
    m.save("USB_C_Plug_G-Switch_GT-USB-8016A")


def button():
    """XKB TS-1187A-B-A-B: 5.1 x 5.1, 1.5 high, brass 2.0 mm button."""
    m = Model()
    c = 1.25
    cover = [(-c, -2.55), (c, -2.55), (c, -2.15), (1.6, -2.15), (2.15, -1.6), (2.15, -c), (2.55, -c), (2.55, c), (2.15, c),
             (2.15, 1.6), (1.6, 2.15), (c, 2.15), (c, 2.55), (-c, 2.55), (-c, 2.15), (-1.6, 2.15), (-2.15, 1.6),
             (-2.15, c), (-2.55, c), (-2.55, -c), (-2.15, -c), (-2.15, -1.6), (-1.6, -2.15), (-c, -2.15)]
    m.slab(BLACK, [(-1.4, -2.4), (1.4, -2.4), (2.4, -1.4), (2.4, 1.4), (1.4, 2.4), (-1.4, 2.4), (-2.4, 1.4), (-2.4, -1.4)],
           .02, .6)
    m.slab(STEEL, cover, .1, .9, bevel=.08, shine=.6)
    m.slab(STEEL, [(-.85, -1.85), (.85, -1.85), (1.85, -.85), (1.85, .85), (.85, 1.85), (-.85, 1.85), (-1.85, .85),
                   (-1.85, -.85)], .9, 1.2, bevel=.08, shine=.6)
    m.slab(GOLD, circle(0, 0, 1), 1.2, 1.5, bevel=.07, shine=.6)
    for x in (-1, 1):
        for y in (-1.85, 1.85):
            a, b = sorted((x * 1.9, x * 3.25))
            m.box(SILVER, a, b, y - .25, y + .25, .02, .2, shine=.6)
    m.save("SW_Push_1P1T_XKB_TS-1187A")


for make in (module, usb_a, usb_c, button):
    make()
