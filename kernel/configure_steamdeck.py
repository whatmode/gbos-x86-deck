#!/usr/bin/env python3
"""Apply a conservative Steam Deck LCD kernel config overlay.

Usage: configure_steamdeck.py BASE.config OUT.config
Run the kernel tree's olddefconfig afterwards and inspect the resolved symbols.
This does not fetch firmware, build modules, or claim the overlay is validated.
"""
import re
import sys

OVERRIDES = {
    "DRM": "y", "DRM_AMDGPU": "m", "DRM_AMD_DC": "y",
    "HID": "y", "HID_STEAM": "m", "HIDRAW": "y",
    "INPUT": "y", "INPUT_EVDEV": "y", "INPUT_UINPUT": "m",
    "HID_MULTITOUCH": "m", "I2C_HID": "m", "I2C_HID_ACPI": "m",
    "MMC": "y", "MMC_BLOCK": "y", "MMC_SDHCI": "y", "MMC_SDHCI_PCI": "m",
    "RTW88": "m", "RTW88_PCI": "m", "RTW88_8822CE": "m",
    "BT": "m", "BT_HCIBTUSB": "m", "BT_RTL": "m",
    "CFG80211": "m", "MAC80211": "m",
    "USB_XHCI_HCD": "y", "USB_XHCI_PCI": "y", "USB_STORAGE": "y", "USB_UAS": "y",
    "USB_TYPEC": "m", "TYPEC": "m",
    "THERMAL": "y", "HWMON": "y", "POWER_SUPPLY": "y",
    "ACPI_BATTERY": "y", "ACPI_BUTTON": "y",
    "PM": "y", "PM_SLEEP": "y", "SUSPEND": "y", "FW_LOADER": "y",
}

def parse(src):
    values = {}
    for line in src.splitlines():
        m = re.match(r"CONFIG_(\\w+)=(.*)", line)
        if m:
            values[m.group(1)] = m.group(2)
        else:
            m = re.match(r"# CONFIG_(\\w+) is not set", line)
            if m:
                values[m.group(1)] = "n"
    return values

def render(values):
    return "".join("# CONFIG_%s is not set\\n" % k if v == "n" else "CONFIG_%s=%s\\n" % (k, v)
                   for k, v in sorted(values.items()))

def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    values = parse(open(sys.argv[1], encoding="utf-8").read())
    values.update(OVERRIDES)
    with open(sys.argv[2], "w", encoding="utf-8") as out:
        out.write(render(values))

if __name__ == "__main__":
    main()
