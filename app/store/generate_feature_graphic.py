"""Render the Play feature graphic from the project's existing SVG illustration."""

import ast
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
STORE = Path(__file__).resolve().parent
source = ast.parse((ROOT / "site/gen.py").read_text())
scene = next(
    ast.literal_eval(node.value)
    for node in source.body
    if isinstance(node, ast.Assign)
    and any(isinstance(target, ast.Name) and target.id == "SCENE" for target in node.targets)
)
inner = scene[scene.index("<defs>") : -len("</svg>")]
inner = inner.replace('<rect y="470" width="1200" height="90" fill="#0052a3"/>', "")
svg = STORE / "feature-graphic.svg"
svg.write_text(
    '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="500" viewBox="0 0 1024 500">'
    '<rect width="1024" height="500" fill="#0066cc"/>'
    '<g transform="translate(170 115) scale(.66)">'
    + inner
    + '</g><rect y="450" width="1024" height="50" fill="#0052a3"/>'
    '<g fill="white" font-family="Helvetica Neue,Arial,sans-serif">'
    '<text x="52" y="94" font-size="70" font-weight="700" letter-spacing="-3">Doppio</text>'
    '<text x="54" y="137" font-size="25">Control a USB host from your phone</text>'
    '<text x="54" y="483" font-size="21">Keyboard · Mouse · Gamepad · GPS</text>'
    '</g></svg>'
)
subprocess.run(["rsvg-convert", "-w", "1024", "-h", "500", str(svg), "-o", str(STORE / "feature-graphic.png")], check=True)
