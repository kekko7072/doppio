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

Ordering steps are in the [README](../README.md#get-one-made).

### Before plugging one into a computer

1. Look for solder bridges on both USB plugs.
2. Measure resistance between 5 V and ground, and 3.3 V and ground. Neither may be a short.
3. Power it from a current-limited USB supply and measure 3.3 V on the regulator's output (C2).
4. Hold PAIR, plug into a computer, and look for an Espressif USB device.

### Load the firmware

1. Install Espressif's tool: `pipx install esptool`.
2. Download `Doppio-D1001-firmware.bin` from the [releases](https://github.com/kekko7072/doppio/releases).
3. Hold PAIR, plug in, let go. Run `esptool --chip esp32s3 write-flash 0 Doppio-D1001-firmware.bin`.
4. Unplug and plug in again. The computer should now see a keyboard.
5. Press PAIR (slow blinking), then connect in the app.

This also erases paired phones and Wi-Fi settings.

### First tests on a real board

Nobody has done these yet. Please report results in an issue, including what works.

- The host lists a keyboard, and typing in the app arrives. Try both plugs, one at a time.
- A phone cannot connect without PAIR, and can reconnect after a power cut.
- Hold a key in the app and switch the phone's Bluetooth off: the key is released on the host.
- Change profile ten times in a row. Play a sequence. Switch Caps Lock and see it in the app.
- Turn on the agent server in the dongle while the app is connected, and use both for ten minutes.
- Hold PAIR for 5 seconds: fast blinking, and the phone has to pair again.

### Checks

`hardware/build.sh` stops if any of these fails:

- electrical rules, layout rules and schematic-to-board match, in KiCad
- `test/check_pins.py`: every important pin against tables copied from the datasheets
- `test/simulate.py`: the power path in ngspice, with a strong host, a weak host and a long extension
  cable, under full radio load. LTspice can open the circuits it writes to `build/`.

These prove the design is consistent and has margin. Only a real board proves that it works.

### Change the board

`hardware/tools/design.py` holds every part, connection and position. `hardware/build.sh`
regenerates the schematic, board and order files, and stops if a check fails. Autorouting can
differ between runs, so look at the board again after each rebuild.

KiCad has no 3D model for the module, the plugs or the button. `tools/gen_models.py` draws them from
their datasheets, and `render.sh` makes the picture of the assembled board.

## USB vendor and product IDs

The included profiles use pid.codes' shared **test** IDs (`0x1209`, `0x0001` to `0x0003`).
They are for development only. A distributed product needs its own PID. pid.codes only
accepts projects under a recognised open source license, which PolyForm Noncommercial is not.
Espressif [allocates PIDs](https://github.com/espressif/usb-pids) under its own vendor ID to
devices built on its chips, so that is the route to try first.

## Selling boards

Using a certified module does not certify the product. In the EU a sold device still needs
its own CE assessment, including radio, EMC and RoHS.
