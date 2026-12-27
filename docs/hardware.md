# Hardware guide

## Doppio One, revision A

A 25.2 × 43.4 mm two-layer board. **Not yet manufactured or tested.** Order the minimum
quantity first.

| Part | Why it is there |
| --- | --- |
| ESP32-S3-WROOM-1-N8R2 | USB device, Bluetooth LE and Wi-Fi in one pre-certified module. The bare chip is about $1.20 cheaper, but then the antenna, crystal and radio certification are yours to solve |
| USB-C socket and two 5.1 kΩ resistors | Works with any cable: C to C, or C to A for older hosts |
| AMS1117-3.3 | Turns 5 V from USB into 3.3 V. No extra assembly fee at JLCPCB |
| USBLC6-2SC6 | Protects the USB pins from static discharge |
| Button | Pairing, and firmware loading when held while plugging in |
| LED, capacitors, resistors | Status, stable power, clean start-up |

Left out on purpose: reset button (replug instead), USB serial chip (the ESP32-S3 has its own),
battery (the host supplies power).

### Order it from JLCPCB

1. Upload `hardware/jlcpcb/gerbers.zip`. Two layers, 1.6 mm, everything else default.
2. Turn on PCB Assembly: Economic, top side.
3. Upload `bom.csv` and `cpl.csv`.
4. **Check every part's rotation in the preview**, above all U2, U3, J1 and D1. JLCPCB's
   zero-degree positions sometimes differ from KiCad's. Pin 1 marks must line up.
5. Check that the module's antenna is at the edge opposite the USB socket.

### Before plugging one into a computer

1. Look for solder bridges on the USB socket.
2. Measure resistance between 5 V and ground, and 3.3 V and ground. Neither may be a short.
3. Power it from a current-limited USB supply and measure 3.3 V on the regulator's tab.
4. Hold PAIR, plug into a computer, and look for an Espressif USB device.

### Change the board

`hardware/tools/design.py` holds every part, connection and position. `hardware/build.sh`
regenerates the schematic, board and order files, and stops if a check fails. Autorouting can
differ between runs, so look at the board again after each rebuild.

## USB vendor and product IDs

The included profiles use pid.codes' shared **test** IDs (`0x1209`, `0x0001` to `0x0003`).
They are for development only. A distributed product needs its own PID. pid.codes only
accepts projects under a recognised open source license, which PolyForm Noncommercial is not.
Espressif [allocates PIDs](https://github.com/espressif/usb-pids) under its own vendor ID to
devices built on its chips, so that is the route to try first.

## Selling boards

Using a certified module does not certify the product. In the EU a sold device still needs
its own CE assessment, including radio, EMC and RoHS.
