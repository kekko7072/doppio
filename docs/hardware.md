# Hardware guide

## Model D1001

A 37 × 22.4 mm two-layer blue board, plus the plugs. **Not yet manufactured or tested.** Order
the minimum quantity first. A changed board gets the next model number.

| Part | Why it is there |
| --- | --- |
| ESP32-S3-MINI-1-N8 | USB device, Bluetooth LE and Wi-Fi in one small pre-certified module |
| USB-A plug and USB-C plug | One goes straight into the host. Both share the same data pins, so use one end at a time |
| Two B5819W diodes | One per plug, so power never flows out of the plug you are not using |
| ME6211 regulator | Turns 5 V from USB into 3.3 V, and still works after the diode's voltage drop |
| USBLC6-2SC6 | Protects the USB pins from static discharge |
| Button | Pairing, and firmware loading when held while plugging in |
| LED, capacitors, resistors | Status, stable power, clean start-up |

Left out on purpose: reset button (replug instead), USB serial chip (the ESP32-S3 has its own),
battery (the host supplies power).

### Order it from JLCPCB

1. Upload `hardware/jlcpcb/gerbers.zip`. Two layers, 1.6 mm, everything else default.
2. Choose 5 boards, blue, and turn on PCB Assembly: **Standard**, top side. JLCPCB does not fit the
   module or the plugs on its Economic line.
3. Upload `bom.csv` and `cpl.csv`.
4. **Check every part's rotation in the preview**, above all J1, J2, U1, U2, U3 and D1 to D3. JLCPCB's
   zero-degree positions sometimes differ from KiCad's. Pin 1 marks must line up.
5. Check that the module's antenna is at the long edge without parts, and that both plugs point outwards.

### Before plugging one into a computer

1. Look for solder bridges on both USB plugs.
2. Measure resistance between 5 V and ground, and 3.3 V and ground. Neither may be a short.
3. Power it from a current-limited USB supply and measure 3.3 V on the regulator's output (C2).
4. Hold PAIR, plug into a computer, and look for an Espressif USB device.

### Change the board

`hardware/tools/design.py` holds every part, connection and position. `hardware/build.sh`
regenerates the schematic, board and order files, and stops if a check fails. Autorouting can
differ between runs, so look at the board again after each rebuild.

On 27 December 2026 JLCPCB quoted $116.14 for 5 assembled boards, before shipping and tax. Most of
that is fixed set-up cost, so more boards cost far less each.

## USB vendor and product IDs

The included profiles use pid.codes' shared **test** IDs (`0x1209`, `0x0001` to `0x0003`).
They are for development only. A distributed product needs its own PID. pid.codes only
accepts projects under a recognised open source license, which PolyForm Noncommercial is not.
Espressif [allocates PIDs](https://github.com/espressif/usb-pids) under its own vendor ID to
devices built on its chips, so that is the route to try first.

## Selling boards

Using a certified module does not certify the product. In the EU a sold device still needs
its own CE assessment, including radio, EMC and RoHS.
