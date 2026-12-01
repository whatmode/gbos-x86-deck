#!/usr/bin/env python3
"""Apply a conservative Steam Deck LCD kernel config overlay.

Usage: configure_steamdeck.py BASE.config OUT.config
       configure_steamdeck.py --check RESOLVED.config
Run olddefconfig first, then use --check to verify the resolved symbols.
This does not fetch firmware, build modules, or claim the overlay is validated.
"""
import re
import sys

OVERRIDES = {
    "LOCALVERSION": '"-gbos-decklcd"', "LOCALVERSION_AUTO": "n",
    "DRM": "y", "DRM_AMDGPU": "m", "DRM_AMD_DC": "y",
    "HID": "y", "HID_STEAM": "m", "HIDRAW": "y", "STEAM_FF": "y",
    "INPUT": "y", "INPUT_EVDEV": "y", "INPUT_UINPUT": "m",
    "I2C": "y", "I2C_DESIGNWARE_CORE": "y", "I2C_DESIGNWARE_PLATFORM": "y",
    # Van Gogh Deck I2C is shared with the PSP; keep the arbitration path enabled.
    # CRYPTO_DEV_CCP is the menu guard: drivers/crypto/ccp/Kconfig (CCP_DD, SP_PSP) is only sourced inside it.
    "AMD_IOMMU": "y", "CRYPTO_DEV_CCP": "y", "CRYPTO_DEV_CCP_DD": "y", "CRYPTO_DEV_SP_PSP": "y",
    "I2C_DESIGNWARE_AMDPSP": "y",
    "SPI": "y", "SPI_MASTER": "y",
    "HID_MULTITOUCH": "m", "I2C_HID": "m", "I2C_HID_ACPI": "m",
    # MMC_SDHCI stays a module: kernel/stage0_modules.txt ships sdhci.ko in the stage0 initramfs, and a built-in sdhci
    # stopped kernel/make_stage0_initramfs.sh ("missing module: kernel/drivers/mmc/host/sdhci.ko") in the first pinned build.
    "MMC": "y", "MMC_BLOCK": "y", "MMC_SDHCI": "m", "MMC_SDHCI_PCI": "m",
    "RTW88": "m", "RTW88_PCI": "m", "RTW88_8822CE": "m",
    # BT_RTL has no prompt: only BT_HCIBTUSB_RTL (default y) selects it, so request the selector too.
    "BT": "m", "BT_HCIBTUSB": "m", "BT_HCIBTUSB_RTL": "y", "BT_RTL": "m",
    "CFG80211": "m", "MAC80211": "m",
    "USB_XHCI_HCD": "y", "USB_XHCI_PCI": "y", "USB_STORAGE": "y", "USB_UAS": "y",
    # The Type-C class is TYPEC; there is no USB_TYPEC symbol in the pinned tree (or upstream).
    "TYPEC": "m",
    "THERMAL": "y", "HWMON": "y", "POWER_SUPPLY": "y", "AMD_PMC": "m",
    # Steam Deck LCD is Van Gogh; enable the ACP5x/Vangogh ASoC path as modules.
    "SND_SOC_AMD_ACP5x": "m", "SND_SOC_AMD_VANGOGH_MACH": "m",
    "ACPI_BATTERY": "y", "ACPI_BUTTON": "y",
    # ZRAM swap avoids SD-backed swap writes; the service uses zstd compression.
    "ZRAM": "m", "ZSTD_COMPRESS": "y",
    "PM": "y", "PM_SLEEP": "y", "SUSPEND": "y", "FW_LOADER": "y",
}

# Symbols without a prompt that the requested drivers select. They are not written into the config (olddefconfig derives
# them from the selects), but --check requires each to resolve to m or y, so a dependency the pinned kernel's Kconfig
# drops is caught on the host instead of as a missing module on the Deck. Sources: upstream v6.18 Kconfig
# (sound/soc/amd/Kconfig, drivers/net/wireless/realtek/rtw88/Kconfig, drivers/hid/i2c-hid/Kconfig, drivers/hid/Kconfig);
# still to be confirmed against the pinned Android kernel tree.
SELECTED = (
    "SND_SOC",              # ASoC itself (sound/soc/amd/Kconfig is sourced from it)
    "SND_AMD_ACP_CONFIG",   # selected by SND_SOC_AMD_ACP5x and SND_SOC_AMD_VANGOGH_MACH
    "SND_SOC_NAU8821",      # Jupiter headset codec, selected by SND_SOC_AMD_VANGOGH_MACH
    "SND_SOC_CS35L41_SPI",  # Jupiter speaker amps, selected by SND_SOC_AMD_VANGOGH_MACH
    "SND_SOC_MAX98388",     # alternative amp the same machine driver selects
    "RTW88_CORE", "RTW88_8822C",  # selected by RTW88_8822CE (the firmware requests live in rtw88_8822c)
    "I2C_HID_CORE",         # selected by I2C_HID_ACPI
    "INPUT_FF_MEMLESS",     # selected by STEAM_FF
)

def parse(src):
    values = {}
    for line in src.splitlines():
        m = re.match(r"CONFIG_(\w+)=(.*)", line)
        if m:
            values[m.group(1)] = m.group(2)
        else:
            m = re.match(r"# CONFIG_(\w+) is not set", line)
            if m:
                values[m.group(1)] = "n"
    return values

def render(values):
    return "".join("# CONFIG_%s is not set\n" % k if v == "n" else "CONFIG_%s=%s\n" % (k, v)
                   for k, v in sorted(values.items()))

def main():
    if len(sys.argv) == 3 and sys.argv[1] == "--check":
        values = parse(open(sys.argv[2], encoding="utf-8").read())
        bad = {k: (values.get(k, "n"), wanted) for k, wanted in OVERRIDES.items()
               if values.get(k, "n") != wanted}
        bad.update({k: (values.get(k, "n"), "m or y (selected)") for k in SELECTED
                    if values.get(k, "n") not in ("m", "y")})
        if bad:
            for key, (actual, wanted) in sorted(bad.items()):
                print(f"UNRESOLVED CONFIG_{key}: got {actual}, wanted {wanted}")
            raise SystemExit(1)
        print(f"PASS: all {len(OVERRIDES)} Steam Deck LCD config requests and "
              f"{len(SELECTED)} selected dependencies resolved")
        return
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    values = parse(open(sys.argv[1], encoding="utf-8").read())
    values.update(OVERRIDES)
    with open(sys.argv[2], "w", encoding="utf-8") as out:
        out.write(render(values))

if __name__ == "__main__":
    main()
