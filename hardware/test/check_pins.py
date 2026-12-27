"""Checks the board's netlist against pin tables copied from the datasheets, not from design.py.

A wrong pin here means dead boards, so this list is written independently on purpose.
Usage: check_pins.py build/D1001.net
"""
import re
import sys

net = open(sys.argv[1] if len(sys.argv) > 1 else "build/D1001.net").read()
pins = {}
for block in re.split(r"\(net\s", net.split("(nets", 1)[1])[1:]:
    name = re.search(r'\(name "([^"]*)"\)', block).group(1).lstrip("/")
    for ref, pin in re.findall(r'\(node\s+\(ref "([^"]+)"\)\s+\(pin "([^"]+)"\)', block):
        pins[ref, pin] = name

# (part, pin): signal, from the manufacturers' pin tables
DATASHEET = {
    ("U1", "3"): "3V3", ("U1", "45"): "EN", ("U1", "4"): "GPIO0", ("U1", "23"): "USB-", ("U1", "24"): "USB+",
    ("U1", "25"): "GPIO21", **{("U1", str(p)): "GND" for p in (1, 2, 42, 43, *range(46, 66))},
    ("J1", "A1"): "GND", ("J1", "A5"): "CC", ("J1", "A6"): "USB+", ("J1", "A7"): "USB-", ("J1", "A9"): "5V-C",
    ("J2", "1"): "5V-A", ("J2", "2"): "USB-", ("J2", "3"): "USB+", ("J2", "4"): "GND",
    ("U2", "1"): "5V", ("U2", "2"): "GND", ("U2", "3"): "5V", ("U2", "5"): "3V3",
    ("U3", "1"): "USB+", ("U3", "6"): "USB+", ("U3", "3"): "USB-", ("U3", "4"): "USB-", ("U3", "2"): "GND",
    ("U3", "5"): "5V",
    ("D2", "1"): "5V", ("D2", "2"): "5V-C", ("D3", "1"): "5V", ("D3", "2"): "5V-A",  # pin 1 is the cathode
    ("D1", "1"): "GND", ("SW1", "1"): "GPIO0", ("SW1", "2"): "GND", ("R1", "1"): "CC", ("R1", "2"): "GND",
}
# Boot pins that must be left to the chip's own pull resistors, or the module may not start.
UNCONNECTED = [("U1", "41"), ("U1", "44"), ("U1", "7"), ("U1", "26"), ("U2", "4")]

errors, signal_net = [], {}
for key, signal in DATASHEET.items():
    got = pins.get(key)
    if got is None or signal_net.setdefault(signal, got) != got:
        errors.append(f"{key[0]} pin {key[1]} should be {signal} ({signal_net.get(signal)}) but is {got}")
if len(set(signal_net.values())) != len(signal_net):
    errors.append(f"signals shorted together: {signal_net}")
for key in UNCONNECTED:
    if not pins.get(key, "unconnected").startswith("unconnected"):
        errors.append(f"{key[0]} pin {key[1]} must stay unconnected but is {pins[key]}")
print("\n".join(errors) or f"{len(DATASHEET)} pins match the datasheets")
sys.exit(bool(errors))
