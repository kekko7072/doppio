"""Simulates the power path of the D1001 with ngspice and fails if any limit is broken.

Part values come from design.py; behaviour and limits from the datasheets. LTspice can open the
circuit written to build/*.cir. It proves the design has margin, not that a real board works.
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from design import PARTS  # noqa: E402

BUILD = ROOT / "build"
BUILD.mkdir(exist_ok=True)


def value(ref):
    n, unit = re.match(r"([\d.]+)(uF|nF|k)", PARTS[ref][1]).groups()
    return float(n) * {"uF": 1e-6, "nF": 1e-9, "k": 1e3}[unit]


C_IN = value("C1") * .5          # ceramic capacitors lose about half their value at 5 V
C_OUT = (value("C2") + value("C4")) * .6 + value("C3")
R_EN, C_EN, R_LED = value("R3"), value("C5"), value("R4")


def run(name, volts, ohms, henries, plug="c"):
    """Plugs in at 1 ms. Radio peaks of 355 mA (Wi-Fi at full power) plus 45 mA for everything else."""
    host, other = ("vc", "va") if plug == "c" else ("va", "vc")
    (BUILD / f"{name}.cir").write_text(f"""* Doppio D1001 power path: {name}
Vhost src 0 PWL(0 0 1m 0 1.001m {volts})
Rhost src h1 {ohms}
Lhost h1 {host} {henries}
Rother {other} 0 10
* B5819W: at most 0.6 V at 1 A
.model B5819W D(Is=8u N=1.15 Rs=0.18 Cjo=300p BV=40 IBV=1m)
D2 vc vsys B5819W
D3 va vsys B5819W
C1 vsys c1 {C_IN}
Rc1 c1 0 5m
* ESD part across the supply
.model ESD D(BV=6.5 IBV=1m Rs=0.5)
D9 0 vsys ESD
* ME6211C33: 1.3 ohm dropout, foldback from 500 mA down to 120 mA into a short
Breg vsys v33 I=(V(vsys)>1.5)*max(0,min(0.12+0.38*min(1,max(0,V(v33))/3.0), min((3.3-V(v33))*60+0.0001, max(0,V(vsys)-V(v33))/1.3)))
C2 v33 c2 {C_OUT}
Rc2 c2 0 4m
* The module draws nothing useful before it leaves reset at 20 ms, then full radio peaks
Bload v33 0 I=(V(v33)>2)*(0.045+0.355*V(tx))
Vtx tx 0 PULSE(0 1 25m 2u 2u 3m 5m)
R3 v33 en {R_EN}
C5 en 0 {C_EN}
.model RED D(Is=1e-19 N=1.8 Rs=8)
R4 v33 led {R_LED}
D1 led 0 RED
.tran 1u 60m 0 1u
.control
run
meas tran vsys_max MAX v(vsys)
meas tran v33_max MAX v(v33)
meas tran v33_min MIN v(v33) from=15m to=60m
meas tran v33_ok WHEN v(v33)=3.0 RISE=1
meas tran en_high WHEN v(en)=2.475 RISE=1
meas tran other_max MAX v({other})
let vr = v(v33)-v(led)
meas tran v_r4 AVG vr from=25m to=60m
quit
.endc
.end
""")
    out = subprocess.run(["ngspice", "-b", str(BUILD / f"{name}.cir")], capture_output=True, text=True).stdout
    return {k: float(v) for k, v in re.findall(r"^(\w+)\s*=\s*([-\d.eE+]+)", out, re.M)}


failed = False


def check(text, ok):
    global failed
    failed |= not ok
    print(f"  {'ok  ' if ok else 'FAIL'} {text}")


for name, volts, ohms, henries, plug in [
    ("strong_host", 5.25, .1, 100e-9, "c"),
    ("weak_host", 4.65, .4, 200e-9, "a"),          # sags to 4.5 V at full load
    ("long_extension", 5.25, .15, 1e-6, "a"),      # 1 m of cable rings when plugged in
]:
    print(name)
    m = run(name, volts, ohms, henries, plug)
    if len(m) < 7:
        check(f"simulation finished (got {sorted(m)})", False)
        continue
    check(f"3.3 V stays at {m['v33_min']:.2f} to {m['v33_max']:.2f} V under full radio load (module needs 3.0 to 3.6)",
          m["v33_min"] >= 3.0 and m["v33_max"] <= 3.6)
    check(f"regulator input peaks at {m['vsys_max']:.2f} V (limit 6.5)", m["vsys_max"] < 6.5)
    wait = (m["en_high"] - m["v33_ok"]) * 1e3
    check(f"module leaves reset {wait:.1f} ms after its supply is good (needs 0.05)", wait > .05)
    check(f"unused plug carries {m['other_max'] * 1e3:.1f} mV into 10 ohm", m["other_max"] < .05)
    led = m["v_r4"] / R_LED
    check(f"LED current {led * 1e3:.1f} mA (0.5 to 5)", 5e-4 < led < 5e-3)

# Heat: typical use is Bluetooth and Wi-Fi listening, with the radio sending a tenth of the time.
watts = (5.25 - .35 - 3.3) * (.1 + .1 * .355)
print("heat")
check(f"regulator dissipates {watts:.2f} W in typical use (limit 0.30)", watts < .30)
sys.exit(failed)
