"""Run freerouting on the placed board. It sometimes hangs, so each try has a time limit."""
import os
import subprocess
import sys
from pathlib import Path

WORK = Path(__file__).resolve().parent.parent / "build"
DSN, SES = WORK / "doppio-one.dsn", WORK / "doppio-one.ses"
TRIES, LIMIT = 3, 90  # a normal run takes about ten seconds

cmd = [os.environ.get("JAVA", "java"), "-Djava.awt.headless=true", "-jar",
       os.environ["FREEROUTING_JAR"], "--gui.enabled=false", "-mp", "60",
       "-de", str(DSN), "-do", str(SES)]
SES.unlink(missing_ok=True)
for n in range(1, TRIES + 1):
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=LIMIT).stdout
    except subprocess.TimeoutExpired:
        print(f"router hung, try {n} of {TRIES}")
        continue
    if SES.exists():
        print(next((l for l in out.splitlines() if "session completed" in l), "routed"))
        sys.exit()
sys.exit("routing failed")
