"""Generate kicad/doppio-one.kicad_sch from design.py and KiCad's own symbols."""
import os
import re
import sys
import uuid
from pathlib import Path

from design import PARTS

OUT = Path(__file__).resolve().parent.parent / "kicad" / "doppio-one.kicad_sch"
SYMBOLS = Path(os.environ.get(
    "KICAD_SYMBOL_DIR",
    "/Applications/KiCad/KiCad.app/Contents/SharedSupport/symbols"))
PROJECT = "doppio-one"


def uid(name):  # stable ids keep regenerated files diffable
    return str(uuid.uuid5(uuid.NAMESPACE_URL, "https://doppio.vezz.io/" + name))


ROOT = uid("root")
TOKEN = re.compile(r'"(?:\\.|[^"\\])*"|[()]|[^\s()]+')


def parse(text):
    stack, cur = [], []
    for tok in TOKEN.findall(text):
        if tok == "(":
            stack.append(cur)
            cur = []
        elif tok == ")":
            done, cur = cur, stack.pop()
            cur.append(done)
        else:
            cur.append(tok)
    return cur[0]


def dump(node, depth=0):
    if isinstance(node, str):
        return node
    if all(isinstance(n, str) for n in node):
        return "(" + " ".join(node) + ")"
    pad = "\n" + "\t" * (depth + 1)
    out = "("
    for i, n in enumerate(node):
        out += (" " if i else "") + n if isinstance(n, str) else pad + dump(n, depth + 1)
    return out + "\n" + "\t" * depth + ")"


_libs = {}


def lib_symbol(lib_id):
    """Return a self-contained copy of a library symbol (inheritance resolved)."""
    lib, name = lib_id.split(":")
    if lib not in _libs:
        tree = parse((SYMBOLS / f"{lib}.kicad_sym").read_text())
        _libs[lib] = {n[1].strip('"'): n for n in tree if isinstance(n, list) and n[0] == "symbol"}
    node = _libs[lib][name]
    parent = next((n[1].strip('"') for n in node if n[0] == "extends"), None)
    if parent:
        base = lib_symbol(f"{lib}:{parent}")
        own = {n[1]: n for n in node if n[0] == "property"}
        merged = [own.pop(n[1], n) if n[0] == "property" else n for n in base]
        node = merged[:2] + list(own.values()) + merged[2:]
        node = [["symbol", n[1].replace(parent, name, 1)] + n[2:]
                if isinstance(n, list) and n[0] == "symbol" else n for n in node]
    return ["symbol", f'"{lib_id}"'] + node[2:]


def pins(symbol):
    for unit in symbol:
        if isinstance(unit, list) and unit[0] == "symbol":
            for p in unit:
                if isinstance(p, list) and p[0] == "pin":
                    at = next(n for n in p if n[0] == "at")
                    num = next(n for n in p if n[0] == "number")[1].strip('"')
                    yield num, float(at[1]), float(at[2]), int(float(at[3]))


def prop(name, value, x, y, hide=False):
    vis = " (hide yes)" if hide else ""
    return f'(property "{name}" "{value}" (at {x} {y} 0){vis} (effects (font (size 1.27 1.27))))'


def place(ref, lib_id, value, footprint, lcsc, mpn, nets, x, y):
    sym = lib_symbol(lib_id)
    points = list(pins(sym))
    known = {p[0] for p in points}
    if set(nets) - known:
        sys.exit(f"{ref}: unknown pins {set(nets) - known}")
    top = y - max([p[2] for p in points] + [2]) - 5
    side = lib_id.startswith("Device:R") or lib_id.startswith("Device:C")
    rx, ry = (x + 6, y - 1.5) if side else (x, top)
    virtual = ref.startswith("#")
    bom = "yes" if lcsc else "no"
    out = [f'(symbol (lib_id "{lib_id}") (at {x} {y} 0) (unit 1) (exclude_from_sim no) '
           f'(in_bom {bom}) (on_board yes) (dnp no) (uuid "{uid(ref)}")',
           prop("Reference", ref, rx, ry, virtual), prop("Value", value, rx, ry + 2.5, virtual),
           prop("Footprint", footprint, x, y, True), prop("Datasheet", "", x, y, True),
           prop("LCSC", lcsc, x, y, True), prop("MPN", mpn, x, y, True)]
    out += [f'(pin "{n}" (uuid "{uid(ref + n)}"))' for n in sorted(known)]
    out.append(f'(instances (project "{PROJECT}" (path "/{ROOT}" (reference "{ref}") (unit 1)))))')
    # Every connected pin gets a short wire and a global label; the rest are marked unused.
    seen = set()
    for num, px, py, ang in points:
        ax, ay = round(x + px, 4), round(y - py, 4)
        if (ax, ay) in seen:
            continue
        seen.add((ax, ay))
        if num not in nets:
            out.append(f'(no_connect (at {ax} {ay}) (uuid "{uid(ref + num + "nc")}"))')
            continue
        dx, dy, rot, just = {0: (-1, 0, 180, "right"), 180: (1, 0, 0, "left"),
                             90: (0, 1, 270, "right"), 270: (0, -1, 90, "left")}[ang]
        bx, by = round(ax + 2.54 * dx, 4), round(ay + 2.54 * dy, 4)
        out.append(f'(wire (pts (xy {ax} {ay}) (xy {bx} {by})) (stroke (width 0) (type default)) '
                   f'(uuid "{uid(ref + num + "w")}"))')
        out.append(f'(global_label "{nets[num]}" (shape passive) (at {bx} {by} {rot}) '
                   f'(effects (font (size 1.27 1.27)) (justify {just})) (uuid "{uid(ref + num + "l")}"))')
    return sym, "\n".join(out)


def main():
    libs, body = {}, []
    grid = lambda v: round(round(v / 1.27) * 1.27, 4)
    items = [(r, *p[:6], *p[6]) for r, p in PARTS.items()]
    # Tell ERC that these rails are really powered (USB supplies them).
    items += [(f"#FLG{i}", "power:PWR_FLAG", "PWR_FLAG", "", "", "", {"1": n}, 220 + 15 * i, 170)
              for i, n in enumerate(["VSYS", "VBUS_A", "GND"], 1)]
    for ref, lib_id, value, fp, lcsc, mpn, nets, x, y in items:
        sym, text = place(ref, lib_id, value, fp, lcsc, mpn, nets, grid(x), grid(y))
        libs[lib_id] = sym
        body.append(text)
    lib_text = "\n".join(dump(s, 1) for s in libs.values())
    OUT.write_text(
        f'(kicad_sch (version 20250114) (generator "doppio-gen") (uuid "{ROOT}") (paper "A4")\n'
        f'(title_block (title "Doppio One") (rev "B") (company "vezz.io") '
        f'(comment 1 "PolyForm Noncommercial 1.0.0 - commercial use needs permission"))\n'
        f'(lib_symbols\n{lib_text}\n)\n' + "\n".join(body) +
        '\n(sheet_instances (path "/" (page "1")))\n)\n')
    print("wrote", OUT)


if __name__ == "__main__":
    main()
