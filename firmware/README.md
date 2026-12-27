# Firmware

Not written yet. It will use ESP-IDF, TinyUSB and NimBLE, with protocol parsing, profile
validation and macros in plain C that can be tested on a PC against
[`../protocol/vectors.json`](../protocol/vectors.json).

`app/lib/device/sim_dongle.dart` shows the behaviour the firmware has to match.

Pins on Doppio One: USB D- GPIO19, USB D+ GPIO20, button GPIO0 (active low),
status LED GPIO21 (active high), debug UART on TXD0/RXD0.
