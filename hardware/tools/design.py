"""Single source of truth for the Doppio One board: parts, nets and placement.

Used by gen_schematic.py and gen_board.py. Coordinates are millimetres on the
KiCad page; the module origin sits at (100, 100).
"""

R, C = "Resistor_SMD:R_0603_1608Metric", "Capacitor_SMD:C_0603_1608Metric"
TP = "TestPoint:TestPoint_Pad_D1.0mm"

# ref: (symbol, value, footprint, LCSC part, manufacturer part,
#       {pin: net}, sheet position, (board x, board y, rotation))
PARTS = {
    "U1": ("RF_Module:ESP32-S3-WROOM-1", "ESP32-S3-WROOM-1-N8R2",
           "RF_Module:ESP32-S3-WROOM-1", "C2913204", "ESP32-S3-WROOM-1-N8R2",
           {"1": "GND", "40": "GND", "41": "GND", "2": "+3V3", "3": "EN",
            "13": "USB_DM", "14": "USB_DP", "27": "BTN", "23": "LED",
            "37": "TXD0", "36": "RXD0"}, (205, 95), (100, 100, 0)),
    "J1": ("Connector:USB_C_Receptacle_USB2.0_16P", "USB-C 2.0",
           "Connector_USB:USB_C_Receptacle_HRO_TYPE-C-31-M-12", "C165948",
           "TYPE-C-31-M-12",
           {"A4": "VBUS", "A9": "VBUS", "B4": "VBUS", "B9": "VBUS",
            "A1": "GND", "A12": "GND", "B1": "GND", "B12": "GND", "SH": "GND",
            "A5": "CC1", "B5": "CC2", "A6": "USB_DP", "B6": "USB_DP",
            "A7": "USB_DM", "B7": "USB_DM"}, (55, 65), (100, 126.7, 0)),
    "U2": ("Regulator_Linear:AMS1117-3.3", "AMS1117-3.3",
           "Package_TO_SOT_SMD:SOT-223-3_TabPin2", "C6186", "AMS1117-3.3",
           {"1": "GND", "2": "+3V3", "3": "VBUS"}, (55, 130),
           (98.4, 117.6, 0)),
    "U3": ("Power_Protection:USBLC6-2SC6", "USBLC6-2SC6",
           "Package_TO_SOT_SMD:SOT-23-6", "C2827654", "USBLC6-2SC6",
           {"1": "USB_DP", "6": "USB_DP", "3": "USB_DM", "4": "USB_DM",
            "2": "GND", "5": "VBUS"}, (120, 65), (91.2, 117.4, 0)),
    "SW1": ("Switch:SW_Push", "PAIR / BOOT",
            "Button_Switch_SMD:SW_Push_1P1T_XKB_TS-1187A", "C318884",
            "TS-1187A-B-A-B", {"1": "BTN", "2": "GND"}, (120, 130),
            (107.4, 117.1, 0)),
    "D1": ("Device:LED", "STATUS", "LED_SMD:LED_0603_1608Metric", "C2286",
           "KT-0603R", {"1": "GND", "2": "LED_A"}, (120, 155),
           (108.8, 128.2, 0)),
    "R1": ("Device:R", "5.1k", R, "C23186", "0603WAF5101T5E",
           {"1": "CC1", "2": "GND"}, (35, 170), (91.4, 124.2, 0)),
    "R2": ("Device:R", "5.1k", R, "C23186", "0603WAF5101T5E",
           {"1": "CC2", "2": "GND"}, (55, 170), (108.8, 122.6, 0)),
    "R3": ("Device:R", "10k", R, "C25804", "0603WAF1002T5E",
           {"1": "+3V3", "2": "EN"}, (75, 170), (88.6, 104.0, 270)),
    # No pull-up on BTN: GPIO0 has an internal one that is on at reset.
    "R4": ("Device:R", "1k", R, "C21190", "0603WAF1001T5E",
           {"1": "LED", "2": "LED_A"}, (115, 170), (108.8, 126.2, 0)),
    "C1": ("Device:C", "10uF", C, "C96446", "CL10A106MA8NRNC",
           {"1": "VBUS", "2": "GND"}, (135, 170), (91.4, 122.2, 0)),
    "C2": ("Device:C", "22uF", C, "C59461", "CL10A226MQ8NRNC",
           {"1": "+3V3", "2": "GND"}, (155, 170), (108.8, 124.4, 0)),
    "C3": ("Device:C", "100nF", C, "C14663", "CC0603KRX7R9BB104",
           {"1": "+3V3", "2": "GND"}, (175, 170), (88.6, 96.6, 90)),
    "C4": ("Device:C", "22uF", C, "C59461", "CL10A226MQ8NRNC",
           {"1": "+3V3", "2": "GND"}, (195, 170), (88.6, 99.8, 270)),
    "C5": ("Device:C", "1uF", C, "C15849", "CL10A105KB8NNNC",
           {"1": "EN", "2": "GND"}, (215, 170), (88.6, 107.4, 270)),
    # Bare copper pads: free, not assembled, useful for bring-up.
    "TP1": ("Connector:TestPoint", "TXD0", TP, "", "", {"1": "TXD0"},
            (265, 60), (111.2, 97.5, 0)),
    "TP2": ("Connector:TestPoint", "RXD0", TP, "", "", {"1": "RXD0"},
            (265, 80), (111.2, 100, 0)),
    "TP3": ("Connector:TestPoint", "GND", TP, "", "", {"1": "GND"},
            (265, 100), (111.2, 102.5, 0)),
}

BOARD = (87.4, 87.0, 112.6, 130.4)  # left, top, right, bottom
ANTENNA_BOTTOM = 93.25              # no copper above this line
