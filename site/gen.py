"""Builds site/public. Text used in more than one file lives here once."""
import json
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "public"
URL, REPO = "https://doppio.vezz.io", "https://github.com/kekko7072/doppio"
UPDATED = "2027-01-01"
TITLE = "Doppio: turn your phone into a USB keyboard, trackpad and gamepad"
DESC = ("Doppio by vezz.io is a tiny USB dongle that makes your phone a real wired keyboard, trackpad or gamepad "
        "for any computer or machine, and lets AI agents control it over MCP. Free app, public design files.")
FAQ = [
    ("Can I buy one or use it today?",
     "Not ready-made yet. Finished units are planned once the first boards are built and tested. If you like to build, you can have a board maker produce one from the public files now, at your own risk: no board has been made so far. The app already works with a simulated dongle, so you can try it in your browser."),
    ("Which USB ports does it fit?",
     "Doppio is designed with a USB-A plug on one end and a USB-C plug on the other, so it goes straight into either port without a cable. Use one end at a time."),
    ("Why not just use a Bluetooth keyboard?",
     "Many devices only accept a wired USB keyboard: firmware menus, industrial panels, consoles, or a computer whose Bluetooth is not set up yet. Doppio is a real USB device to them, and needs no driver or software there."),
    ("How does an AI agent control it?",
     "The Doppio app runs an MCP server on your local network. It shows an address and an access key, which you give to Claude or another MCP client. The agent can then type, move the pointer and press buttons through the dongle."),
    ("Is it free and open?",
     "The app and all the design files are free for noncommercial use, and you can change them. Commercial use, including of modified versions, needs permission. The source is public under the PolyForm Noncommercial license."),
    ("Will it use my phone's microphone and camera?",
     "The camera scans QR codes and barcodes and types them. The microphone works through your phone keyboard's dictation; a real USB microphone is planned. A webcam is not planned."),
    ("Is it safe?",
     "Pairing is designed to need a press of the button on the dongle, and every key is released if the connection drops. Doppio is experimental and made for research, development and hobby use. Use it only on devices you own or are allowed to control, at your own risk."),
]
FAQ_HTML = "\n".join(f"<details><summary>{q}</summary><p>{a}</p></details>" for q, a in FAQ)
LD = json.dumps({"@context": "https://schema.org", "@graph": [
    {"@type": "WebSite", "@id": URL + "/#site", "url": URL + "/", "name": "Doppio by vezz.io",
     "alternateName": "Doppio, The Universal USB", "publisher": {"@id": "https://vezz.io/#person"}},
    {"@type": "Person", "@id": "https://vezz.io/#person", "name": "Francesco Vezzani", "url": "https://vezz.io"},
    {"@type": "SoftwareApplication", "name": "Doppio", "url": URL + "/app/", "description": DESC,
     "applicationCategory": "UtilitiesApplication", "operatingSystem": "Web",
     "image": URL + "/og.png", "author": {"@id": "https://vezz.io/#person"}, "isAccessibleForFree": True,
     "offers": {"@type": "Offer", "price": "0", "priceCurrency": "EUR"}},
    {"@type": "FAQPage", "mainEntity": [{"@type": "Question", "name": q,
     "acceptedAnswer": {"@type": "Answer", "text": a}} for q, a in FAQ]},
]}, ensure_ascii=False)

SCENE = '''<svg viewBox="0 0 1200 560" role="img" aria-label="A phone used as a trackpad controls a machine through a small USB dongle plugged into it">
<defs><linearGradient id="m" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#f5f5f7"/><stop offset="1" stop-color="#d2d2d7"/></linearGradient>
<linearGradient id="s" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#0a2540"/><stop offset="1" stop-color="#0b3a6b"/></linearGradient>
<linearGradient id="p" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#3a3a3f"/><stop offset="1" stop-color="#1d1d1f"/></linearGradient></defs>
<rect y="470" width="1200" height="90" fill="#0052a3"/>
<g><rect x="560" y="70" width="520" height="400" rx="26" fill="url(#m)"/><path d="M1040 70h14a26 26 0 0 1 26 26v348a26 26 0 0 1-26 26h-14z" fill="#b8b8bf"/>
<rect x="640" y="112" width="370" height="220" rx="12" fill="#1d1d1f"/><rect x="652" y="124" width="346" height="196" rx="5" fill="url(#s)"/>
<g font-family="ui-monospace,Menlo,monospace" font-size="17" fill="#cfe5ff"><text x="672" y="158">MACHINE SETUP</text><text x="672" y="194">Speed        1200</text><rect x="664" y="207" width="322" height="28" fill="#0066cc"/><text x="672" y="227" fill="#fff">Pressure     4.2 bar</text><text x="672" y="260">Cycle        manual</text><text x="672" y="298" fill="#7fb8f5">USB keyboard connected</text></g>
<g fill="#1d1d1f"><circle cx="668" cy="382" r="15"/><circle cx="718" cy="382" r="15"/><circle cx="768" cy="382" r="15" fill="#c9342b"/></g>
<rect x="586" y="376" width="36" height="16" rx="6" fill="#1d1d1f"/></g>
<g><rect x="414" y="375" width="30" height="18" rx="8" fill="#c7c7cc"/><rect x="566" y="374" width="34" height="20" rx="4" fill="#9a9aa1"/><rect x="440" y="358" width="128" height="52" rx="14" fill="#fff"/><path d="M440 390h128v6a14 14 0 0 1-14 14H454a14 14 0 0 1-14-14z" fill="#d2d2d7"/><circle cx="538" cy="378" r="6" fill="#34c759"/><g fill="none" stroke="#0066cc" stroke-width="4"><rect x="458" y="368" width="20" height="20" rx="5"/><rect x="468" y="368" width="20" height="20" rx="5"/></g></g>
<g fill="none" stroke="#fff" stroke-width="7" stroke-linecap="round"><path d="M420 352a44 44 0 0 0-32-34" opacity=".95"/><path d="M432 326a76 76 0 0 0-50-44" opacity=".6"/><path d="M446 300a108 108 0 0 0-68-54" opacity=".3"/></g>
<g transform="rotate(-9 230 300)"><rect x="112" y="92" width="226" height="440" rx="38" fill="url(#p)"/><rect x="122" y="102" width="206" height="420" rx="30" fill="#fff"/><rect x="190" y="112" width="70" height="17" rx="8.5" fill="#1d1d1f"/>
<text x="142" y="164" font-family="-apple-system,Segoe UI,Roboto,sans-serif" font-size="21" font-weight="700" fill="#1d1d1f">Mouse</text><circle cx="302" cy="157" r="6" fill="#34c759"/>
<rect x="138" y="182" width="138" height="234" rx="18" fill="#e8f1fb"/><rect x="284" y="182" width="28" height="234" rx="14" fill="#e8f1fb"/><path d="M168 376c22-64 46-54 58-130" fill="none" stroke="#0066cc" stroke-width="5" stroke-linecap="round" stroke-dasharray="1 13"/><circle cx="227" cy="240" r="20" fill="#0066cc" opacity=".22"/><circle cx="227" cy="240" r="10" fill="#0066cc"/>
<g fill="#0066cc"><rect x="138" y="430" width="52" height="42" rx="10"/><rect x="199" y="430" width="52" height="42" rx="10" opacity=".25"/><rect x="260" y="430" width="52" height="42" rx="10" opacity=".25"/></g></g></svg>'''

HTML = f'''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{TITLE}</title>
<meta name="description" content="{DESC}">
<link rel="canonical" href="{URL}/">
<meta name="robots" content="index,follow,max-image-preview:large">
<meta name="author" content="Francesco Vezzani">
<meta name="theme-color" content="#0066cc">
<link rel="icon" href="/icon.svg" type="image/svg+xml"><link rel="apple-touch-icon" href="/icon.png">
<link rel="alternate" type="text/markdown" href="/llms.txt" title="Doppio for AI assistants"><link rel="alternate" type="text/markdown" href="/skill.md" title="Agent skill: use Doppio"><link rel="alternate" type="text/markdown" href="/order.md" title="Agent skill: order a Doppio">
<meta property="og:type" content="website"><meta property="og:site_name" content="Doppio by vezz.io">
<meta property="og:title" content="Doppio: the universal USB"><meta property="og:description" content="{DESC}">
<meta property="og:url" content="{URL}/"><meta property="og:image" content="{URL}/og.png">
<meta property="og:image:width" content="1200"><meta property="og:image:height" content="630">
<meta property="og:image:alt" content="A phone controlling a machine through the Doppio USB dongle">
<meta name="twitter:card" content="summary_large_image">
<script type="application/ld+json">{LD}</script>
<style>
:root{{--blue:#0066cc;--ink:#1d1d1f;--soft:#6e6e73;--line:#d2d2d7;--pale:#f5f5f7}}
*{{box-sizing:border-box;min-width:0}}html{{scroll-behavior:smooth;scroll-padding-top:72px}}
body{{margin:0;background:#fff;color:var(--ink);font:17px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,"Helvetica Neue",Arial,sans-serif;-webkit-font-smoothing:antialiased}}
.in{{max-width:1120px;margin:auto;padding-inline:max(20px,4vw)}}
header{{position:sticky;top:0;background:var(--blue);color:#fff;z-index:2}}
header .in{{display:flex;align-items:center;height:68px}}header a{{color:#fff}}.logo{{display:flex;align-items:center;gap:10px;font-weight:700;font-size:22px;letter-spacing:-.03em}}.logo svg{{width:34px;height:22px}}.logo:hover{{text-decoration:none}}
nav{{margin-left:auto;display:flex;align-items:center;gap:28px}}a{{color:var(--blue);text-decoration:none}}a:hover{{text-decoration:underline}}
nav a{{font-size:16px;padding-block:10px}}nav .try{{background:#fff;color:var(--blue);font-weight:600;padding:0 18px;min-height:40px;display:flex;align-items:center;border-radius:20px}}
h1{{font-size:clamp(40px,7vw,76px);line-height:1;letter-spacing:-.045em;margin:0 0 20px;max-width:14ch}}
h2{{font-size:clamp(30px,4.4vw,48px);line-height:1.06;letter-spacing:-.035em;margin:0 0 18px;max-width:20ch}}
h3{{font-size:21px;letter-spacing:-.015em;margin:0 0 6px}}p{{margin:0 0 16px;max-width:64ch}}
.hero{{background:var(--blue);color:#fff;overflow:hidden}}.hero .in{{padding-top:clamp(32px,4.5vw,56px)}}.hero p{{font-size:clamp(18px,2vw,22px);max-width:52ch}}
.hero svg{{display:block;width:100%;height:auto;margin-top:-10px}}
.go{{display:flex;flex-wrap:wrap;gap:12px;margin:28px 0 0}}.go a{{min-height:48px;display:flex;align-items:center;padding:0 22px;border-radius:24px;font-weight:600}}
.hero .go a{{background:#fff;color:var(--blue)}}.hero .go a+a{{background:none;color:#fff;box-shadow:inset 0 0 0 1.5px #fff}}
.hero small{{display:block;margin-top:16px;font-size:15px}}
section{{padding-block:clamp(56px,8vw,104px)}}.pale{{background:var(--pale)}}.dark{{background:#0a2540;color:#fff}}.dark a{{color:#8cc4ff}}
.two{{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:clamp(28px,5vw,72px);align-items:center}}
.story p{{font-size:clamp(20px,2.4vw,27px);line-height:1.4;letter-spacing:-.012em;max-width:36ch}}
ol,ul{{margin:0;padding:0;list-style:none}}.grid{{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:32px;margin-top:36px}}
.grid p,.list p{{color:var(--soft);margin:0}}.grid li{{border-top:2px solid var(--ink);padding-top:16px}}
pre{{overflow-x:auto;background:#061a2e;color:#cfe5ff;padding:20px;border-radius:14px;font:14px/1.6 ui-monospace,Menlo,Consolas,monospace;margin:0 0 16px}}
.price{{font-size:clamp(56px,9vw,104px);font-weight:700;letter-spacing:-.05em;line-height:1;color:var(--blue)}}
.list li{{display:grid;grid-template-columns:150px minmax(0,1fr);gap:20px;padding:18px 0;border-bottom:1px solid var(--line)}}.list b{{color:var(--ink)}}
figure{{margin:0}}figure img{{width:100%;height:auto;display:block;border-radius:18px;background:#fff}}figcaption{{font-size:14px;color:var(--soft);margin-top:10px}}
details{{border-bottom:1px solid var(--line)}}summary{{cursor:pointer;font-weight:600;font-size:19px;padding:18px 0}}details p{{color:var(--soft)}}
footer{{border-top:1px solid var(--line);padding-block:32px;font-size:15px;color:var(--soft)}}footer .in{{display:flex;flex-wrap:wrap;gap:8px 24px}}footer a{{padding-block:6px}}
:focus-visible{{outline:3px solid #ffb800;outline-offset:3px}}
@media(max-width:760px){{.two,.grid{{grid-template-columns:minmax(0,1fr)}}nav a:not(.keep){{display:none}}nav{{gap:18px}}.list li{{grid-template-columns:minmax(0,1fr);gap:4px}}.hero svg{{width:150%;margin-left:-6%}}}}
@media(prefers-reduced-motion:reduce){{html{{scroll-behavior:auto}}}}
</style>
</head>
<body>
<header><div class="in"><a class="logo" href="/"><svg viewBox="200 290 624 444" fill="none" stroke="#fff" stroke-width="64" aria-hidden="true"><rect x="232" y="322" width="380" height="380" rx="96"/><rect x="412" y="322" width="380" height="380" rx="96"/></svg>Doppio</a><nav aria-label="Main"><a href="#agents">AI agents</a><a href="#hardware">Hardware</a><a href="#faq">Questions</a><a class="keep" href="{REPO}">GitHub</a><a class="try keep" href="/app/">Try it</a></nav></div></header>
<main>
<div class="hero"><div class="in">
<h1>The universal USB</h1>
<p>Plug Doppio into any computer or machine and your phone becomes its keyboard, trackpad or gamepad. A real wired one, with nothing to install on the other side.</p>
<div class="go"><a href="/app/">Try it in your browser</a><a href="{REPO}">See the project</a></div>
<small>In development: the app runs with a simulated dongle today. The first boards are not made yet.</small>
{SCENE}</div></div>

<section class="story"><div class="in two">
<div><h2>I always need a keyboard, and I never have one</h2></div>
<div><p>This Christmas I was abroad, fixing the settings of a machine for a company, with half the parts I needed back home.</p><p>I own plenty of keyboards. They are all Bluetooth, and the machine only wanted USB. The one thing I did have was my phone.</p><p>So I started Doppio. <a href="https://vezz.io">Francesco</a></p></div>
</div></section>

<section class="pale"><div class="in"><h2>One dongle, whatever the job needs</h2>
<ul class="grid">
<li><h3>Keyboard</h3><p>Type, dictate or scan a code with your phone. Hold shortcuts and use function keys.</p></li>
<li><h3>Trackpad</h3><p>Move, tap, scroll and drag, or point with the phone in your hand.</p></li>
<li><h3>Gamepad</h3><p>Two sticks, a D-pad and 16 buttons. Tilt the phone to steer.</p></li>
<li><h3>GPS</h3><p>Share your phone’s position. The other side sees a standard USB GPS receiver.</p></li>
<li><h3>Your own device</h3><p>Describe a USB input device or serial port in a small JSON file, and watch every message it sends.</p></li>
<li><h3>Recorded sequences</h3><p>Record once and replay with the same timing. Made for testing the same steps again and again.</p></li>
</ul></div></section>

<section class="dark" id="agents"><div class="in two">
<div><h2>Give your AI agent real hands</h2><p>Tap Start in the app and it becomes an MCP server on your own network. Hand the address and key to your agent, and it can type, click and press buttons on a machine that has never heard of AI.</p><p>No cloud in between. The key changes every time, and one tap stops it and releases every key.</p><p>For agents: <a href="/skill.md">how to use Doppio</a>, <a href="/order.md">how to order one</a>, <a href="/llms.txt">everything in one file</a></p></div>
<div><pre><code>claude mcp add --transport http doppio \\
  http://192.168.1.20:8765/mcp \\
  --header "Authorization: Bearer YOUR_KEY"</code></pre><p>Then ask: “Open the setup menu and set the pressure to 4.2.”</p></div>
</div></section>

<section id="hardware"><div class="in two">
<div><h2>As simple and cheap as it can be</h2><div class="price">$5.55</div><p>in parts per board: 17 parts around one ESP32-S3 module, at JLCPCB’s small-quantity prices on 27 December 2026. The bare board, assembly, shipping and tax come on top.</p><p>USB-A on one end, USB-C on the other, in 37 × 22 mm plus the plugs. The schematic, layout and ready-to-upload order files are public.</p><p><b>Ready-made.</b> Buy one and use it. Planned, once the first boards are built and tested.</p><p><b>Build it.</b> Have a board maker produce it from the public files. Open now, at your own risk. <a href="{REPO}#get-one-made">How to get one made</a></p></div>
<figure><img src="/board.png" width="1568" height="872" loading="lazy" alt="3D render of the assembled Doppio D1001: a small blue board with a USB-C plug on one end, a USB-A plug on the other, the radio module in the middle and a button beside it"><figcaption>Model D1001, fully assembled. This is a computer render: no board has been made yet.</figcaption></figure>
</div></section>

<section class="pale"><div class="in"><h2>Where it stands</h2>
<ul class="list">
<li><b>Ready to try</b><p>App for phone, desktop and browser, and the MCP server, both with a simulated dongle</p></li>
<li><b>Designed</b><p>The D1001 board with USB-A and USB-C plugs, checked by software and not yet manufactured</p></li>
<li><b>Written</b><p>The firmware. It passes its tests on a computer and an emulated chip, and has not run on a real board</p></li>
<li><b>Next</b><p>First boards, then the App Store and Google Play</p></li>
<li><b>Later</b><p>Your phone’s microphone as a USB microphone, storage and MIDI</p></li>
</ul></div></section>

<section id="faq"><div class="in"><h2>Questions</h2>{FAQ_HTML}</div></section>
</main>
<footer><div class="in"><span>Doppio by <a href="https://vezz.io">vezz.io</a></span><a href="{REPO}">GitHub</a><a href="{REPO}/blob/main/COMMERCIAL.md">Commercial use</a><a href="{REPO}/blob/main/DISCLAIMER.md">Disclaimer and acceptable use</a><a href="/privacy">Privacy</a><a href="/llms.txt">llms.txt</a><a href="/skill.md">skill.md</a></div></footer>
</body>
</html>
'''

LLMS = f'''# Doppio by vezz.io

> {DESC}

Status on {UPDATED}: in development. The app and MCP server work with a simulated dongle. The
circuit board is designed but not manufactured. The firmware is written and tested in an emulator, and has not run on hardware. Ready-made units are planned but not on sale. Anyone can have a board maker produce one from the public files, at their own risk.

Key facts:

- Made by Francesco Vezzani (https://vezz.io). Tagline: The Universal USB.
- How it works: app or AI agent -> Bluetooth LE -> ESP32-S3 dongle -> USB -> any host. The host needs no software.
- Built-in devices: keyboard, mouse/trackpad, gamepad, GPS receiver (serial port, NMEA 0183). Custom USB HID devices and serial ports are JSON profiles.
- App: iOS, Android, macOS, Windows, Linux and web, from one Flutter codebase. Not in the app stores yet.
- AI agents: the app runs an MCP server on the local network, protected by an access key.
- Hardware: model D1001, USB-A plug on one end and USB-C plug on the other. 17 parts, about $5.55 in parts per board at JLCPCB small-quantity prices on 27 December 2026,
  before the bare board, assembly, shipping and tax.
- License: PolyForm Noncommercial 1.0.0. Free for noncommercial use, including changes. Commercial use needs permission.
- Planned: phone microphone as a USB microphone, storage, MIDI.

## Docs

- [Overview and quick start]({REPO}/blob/main/README.md)
- [Agent skill]({URL}/skill.md): how an AI agent connects to and operates Doppio
- [Order skill]({URL}/order.md): how to have boards made by JLCPCB or another maker
- [Hardware guide]({REPO}/blob/main/docs/hardware.md): parts, ordering, bring-up
- [Bluetooth protocol]({REPO}/blob/main/protocol/PROTOCOL.md)
- [Profile schema]({URL}/profile.schema.json)
- [Architecture]({REPO}/blob/main/docs/architecture.md)

## Try

- [Browser demo]({URL}/app/): choose "Try without hardware"

## Optional

- [Commercial use]({REPO}/blob/main/COMMERCIAL.md)
- [Disclaimer and acceptable use]({REPO}/blob/main/DISCLAIMER.md)
- [Privacy]({URL}/privacy)

## Questions and answers

''' + "\n\n".join(f"### {q}\n\n{a}" for q, a in FAQ) + "\n"

PRIVACY = f'''<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Doppio privacy policy</title><meta name="description" content="Doppio collects no personal data."><link rel="canonical" href="{URL}/privacy"><link rel="icon" href="/icon.svg"><style>body{{margin:0 auto;max-width:680px;padding:48px 20px;font:17px/1.6 -apple-system,"Segoe UI",Roboto,sans-serif;color:#1d1d1f}}a{{color:#06c}}h1{{letter-spacing:-.03em}}</style></head><body><p><a href="/">Doppio</a></p><h1>Privacy policy</h1><p>Updated 27 December 2026.</p><p><b>The Doppio app collects no personal data.</b> It has no account, no advertising and no analytics, and it sends nothing to us.</p><h2>What stays on your device</h2><p>Custom profiles and recorded sequences are saved only on your device. A recorded sequence contains the keys you pressed while recording. Delete it in the app, or remove the app.</p><h2>Camera and position</h2><p>The camera is used only while you scan a code, and no picture is kept. Your position is used only while you share it: it goes to your dongle and on to the device it is plugged into. It also shows in the app’s log, which is never saved.</p><h2>Connections</h2><p>The app uses Bluetooth to reach your dongle. If you start the MCP server, devices on your local network that have the access key can send input and read the recent message log. The server runs only while you leave it on. What your AI agent does with that data is covered by its own provider’s terms.</p><h2>This website</h2><p>The site sets no cookies and has no analytics. Google Firebase hosts it and processes technical data such as IP addresses to deliver it. The browser demo also loads its fonts and graphics engine from Google servers.</p><h2>Contact</h2><p>Francesco Vezzani, through <a href="https://vezz.io">vezz.io</a> or <a href="{REPO}/issues">GitHub</a>.</p></body></html>'''


def main():
    OUT.mkdir(exist_ok=True)
    w = lambda name, text: (OUT / name).write_text(text)
    w("index.html", HTML)
    w("privacy.html", PRIVACY)
    w("llms.txt", LLMS)
    w("llm.txt", LLMS)  # some tools look for the singular name
    w("robots.txt", f"User-agent: *\nAllow: /\n\nSitemap: {URL}/sitemap.xml\n")
    w("sitemap.xml", '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">'
      + "".join(f"<url><loc>{URL}{p}</loc><lastmod>{UPDATED}</lastmod></url>" for p in ("/", "/privacy", "/llms.txt", "/skill.md", "/order.md")) + "</urlset>\n")
    w("404.html", PRIVACY.split("<p>Updated")[0].replace("Privacy policy", "Page not found")
      .replace("Doppio privacy policy", "Page not found").replace("Doppio collects no personal data.", "Page not found.")
      .replace(f'<link rel="canonical" href="{URL}/privacy">', '<meta name="robots" content="noindex">')
      + '<p>Try the <a href="/">home page</a>.</p></body></html>')
    repo = ROOT.parent
    shutil.copy(repo / "mcp/SKILL.md", OUT / "skill.md")
    shutil.copy(repo / "hardware/order/SKILL.md", OUT / "order.md")
    shutil.copy(repo / "profiles/profile.schema.json", OUT / "profile.schema.json")
    shutil.copy(repo / "app/icon/icon.svg", OUT / "icon.svg")
    shutil.copy(repo / "hardware/render.png", OUT / "board.png")
    subprocess.run(["rsvg-convert", "-w", "180", repo / "app/icon/icon.svg", "-o", OUT / "icon.png"], check=True)
    og = ROOT / "og.svg"
    inner = SCENE[SCENE.index("<defs>"):-len("</svg>")]
    og.write_text(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 630"><rect width="1200" height="630" fill="#0066cc"/>'
                  f'<g transform="translate(200 168) scale(.83)">{inner}</g><rect y="558" width="1200" height="72" fill="#0052a3"/>'
                  '<g font-family="Helvetica Neue,Arial,sans-serif" fill="#fff"><text x="64" y="112" font-size="78" font-weight="700" letter-spacing="-3">Doppio</text>'
                  '<text x="64" y="160" font-size="34">The universal USB</text><text x="64" y="606" font-size="26">doppio.vezz.io</text></g></svg>')
    subprocess.run(["rsvg-convert", "-w", "1200", og, "-o", OUT / "og.png"], check=True)
    og.unlink()
    app = repo / "app/build/web"
    if app.exists():
        shutil.rmtree(OUT / "app", ignore_errors=True)
        shutil.copytree(app, OUT / "app")


main()
