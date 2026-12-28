"""Single source of truth for the Doppio D1001 board: parts, nets and placement.

Used by gen_schematic.py and gen_board.py. Coordinates are millimetres on the
KiCad page; the module origin sits at (100, 100).

The USB-C plug is on the left end, USB-A on the right. The module lies across the board so its
antenna faces the free long edge, away from both metal plugs.
"""

R, C = "Resistor_SMD:R_0603_1608Metric", "Capacitor_SMD:C_0603_1608Metric"
LEFT, TOP, RIGHT, BOTTOM = 82.9, 90.0, 119.9, 112.4  # board edges
PLUGS = 101.7  # height of the line through both plugs

# ref: (symbol, value, footprint, LCSC part, manufacturer part,
#       {pin: net}, sheet position, (board x, board y, rotation))
PARTS = {
    "U1": ("RF_Module:ESP32-S3-MINI-1", "ESP32-S3-MINI-1-N8",
           "RF_Module:ESP32-S2-MINI-1", "C2913206", "ESP32-S3-MINI-1-N8",
           {**{str(p): "GND" for p in (1, 2, 42, 43, *range(46, 66))},
            "3": "+3V3", "45": "EN", "23": "USB_DM", "24": "USB_DP", "4": "BTN",
            "25": "LED"}, (205, 95), (100, 100, 0)),
    # Two plugs, one USB port: use one at a time.
    # Each 5 V pin has its own diode, so the plug that is not in use is never live.
    "J1": ("Connector:USB_C_Plug_USB2.0", "USB-C plug", "doppio:USB_C_Plug_G-Switch_GT-USB-8016A",
           "C2988371", "GT-USB-8016A",
           {**{p: "VBUS_C" for p in ("A4", "A9", "B4", "B9")},
            **{p: "GND" for p in ("A1", "A12", "B1", "B12", "SH")},
            "A5": "CC1", "A6": "USB_DP", "A7": "USB_DM"},
           (55, 65), (LEFT + 2.4, PLUGS, 270)),
    "J2": ("Connector:USB_A", "USB-A plug", "doppio:USB_A_Plug_XUNPU_USB-212-BCW",
           "C720521", "USB-212-BCW",
           {"1": "VBUS_A", "2": "USB_DM", "3": "USB_DP", "4": "GND", "SH": "GND"},
           (50, 115), (RIGHT - 3.42, PLUGS, 90)),
    "D2": ("Device:D_Schottky", "B5819W", "Diode_SMD:D_SOD-123", "C8598", "B5819W SL",
           {"1": "VSYS", "2": "VBUS_C"}, (50, 145), (86.6, 109.3, 180)),
    "D3": ("Device:D_Schottky", "B5819W", "Diode_SMD:D_SOD-123", "C8598", "B5819W SL",
           {"1": "VSYS", "2": "VBUS_A"}, (85, 145), (116.9, 109.9, 0)),
    # Low dropout matters: the diodes leave as little as 4.0 V from a weak host.
    "U2": ("Regulator_Linear:ME6211C33M5", "ME6211C33M5", "Package_TO_SOT_SMD:SOT-23-5",
           "C82942", "ME6211C33M5G-N",
           {"1": "VSYS", "2": "GND", "3": "VSYS", "5": "+3V3"}, (120, 100),
           (90.0, 100.1, 0)),
    "U3": ("Power_Protection:USBLC6-2SC6", "USBLC6-2SC6",
           "Package_TO_SOT_SMD:SOT-23-6", "C2827654", "USBLC6-2SC6",
           {"1": "USB_DP", "6": "USB_DP", "3": "USB_DM", "4": "USB_DM",
            "2": "GND", "5": "VSYS"}, (120, 65), (110.9, 100.0, 0)),
    "SW1": ("Switch:SW_Push", "PAIR / BOOT",
            "Button_Switch_SMD:SW_Push_1P1T_XKB_TS-1187A", "C318884",
            "TS-1187A-B-A-B", {"1": "BTN", "2": "GND"}, (120, 130),
            (110.95, 107.2, 90)),
    "D1": ("Device:LED", "STATUS", "LED_SMD:LED_0603_1608Metric", "C2286",
           "KT-0603R", {"1": "GND", "2": "LED_A"}, (120, 155),
           (106.4, 111.42, 180)),
    "R1": ("Device:R", "5.1k", R, "C23186", "0603WAF5101T5E",
           {"1": "CC1", "2": "GND"}, (35, 170), (89.9, 106.0, 0)),
    "R3": ("Device:R", "10k", R, "C25804", "0603WAF1002T5E",
           {"1": "+3V3", "2": "EN"}, (75, 170), (110.9, 95.7, 0)),
    # No pull-up on BTN: GPIO0 has an internal one that is on at reset.
    "R4": ("Device:R", "1k", R, "C21190", "0603WAF1001T5E",
           {"1": "LED", "2": "LED_A"}, (115, 170), (103.2, 111.42, 0)),
    "C1": ("Device:C", "10uF", C, "C96446", "CL10A106MA8NRNC",
           {"1": "VSYS", "2": "GND"}, (135, 170), (89.9, 102.8, 0)),
    "C2": ("Device:C", "22uF", C, "C59461", "CL10A226MQ8NRNC",
           {"1": "+3V3", "2": "GND"}, (155, 170), (89.9, 104.4, 0)),
    "C3": ("Device:C", "100nF", C, "C14663", "CC0603KRX7R9BB104",
           {"1": "+3V3", "2": "GND"}, (175, 170), (90.0, 95.7, 180)),
    "C4": ("Device:C", "22uF", C, "C59461", "CL10A226MQ8NRNC",
           {"1": "+3V3", "2": "GND"}, (195, 170), (90.0, 97.3, 180)),
    "C5": ("Device:C", "1uF", C, "C15849", "CL10A105KB8NNNC",
           {"1": "EN", "2": "GND"}, (215, 170), (110.9, 97.3, 0)),
}

BOARD = (LEFT, TOP, RIGHT, BOTTOM)
ANTENNA_BOTTOM = 94.75  # no copper above this line
CORNER = 2.0            # corner radius
NOTCH = (LEFT + 2.03, PLUGS - 4.6, PLUGS + 4.6)  # for the USB-C plug: depth, top, bottom

# JLCPCB's idea of a part's centre and zero angle can differ from KiCad's.
# Correction for its placement file: (right mm, down mm, degrees counterclockwise). Seen in its preview.
JLCPCB_FIX = {"U1": (0, 2.55, 0), "U2": (0, 0, -90), "U3": (0, 0, -90)}

# 3D models KiCad does not ship, made by gen_models.py. Pictures only: they change nothing on the board.
MODELS = {"U1": "ESP32-S3-MINI-1", "J1": "USB_C_Plug_G-Switch_GT-USB-8016A",
          "J2": "USB_A_Plug_XUNPU_USB-212-BCW", "SW1": "SW_Push_1P1T_XKB_TS-1187A"}
