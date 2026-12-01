#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
cat > "$tmp/base.config" <<'EOF'
CONFIG_DRM=y
# CONFIG_DRM_AMDGPU is not set
CONFIG_HID_STEAM=y
CONFIG_LOCALVERSION="-test"
EOF
python3 "$ROOT/kernel/configure_steamdeck.py" "$tmp/base.config" "$tmp/out.config"
grep -qx 'CONFIG_DRM_AMDGPU=m' "$tmp/out.config"
grep -qx 'CONFIG_HID_STEAM=m' "$tmp/out.config"
grep -qx 'CONFIG_RTW88_8822CE=m' "$tmp/out.config"
grep -qx 'CONFIG_SND_SOC_AMD_ACP5x=m' "$tmp/out.config"
grep -qx 'CONFIG_SND_SOC_AMD_VANGOGH_MACH=m' "$tmp/out.config"
grep -qx 'CONFIG_SPI=y' "$tmp/out.config"
grep -qx 'CONFIG_SPI_MASTER=y' "$tmp/out.config"
grep -qx 'CONFIG_STEAM_FF=y' "$tmp/out.config"
grep -qx 'CONFIG_AMD_IOMMU=y' "$tmp/out.config"
grep -qx 'CONFIG_CRYPTO_DEV_CCP_DD=y' "$tmp/out.config"
grep -qx 'CONFIG_CRYPTO_DEV_SP_PSP=y' "$tmp/out.config"
grep -qx 'CONFIG_I2C_DESIGNWARE_AMDPSP=y' "$tmp/out.config"
grep -qx 'CONFIG_CRYPTO_DEV_CCP=y' "$tmp/out.config"
grep -qx 'CONFIG_BT_HCIBTUSB_RTL=y' "$tmp/out.config"
grep -qx 'CONFIG_ZRAM=m' "$tmp/out.config"
grep -qx 'CONFIG_ZSTD_COMPRESS=y' "$tmp/out.config"
# The overlay alone is not a resolved config: the selected dependencies only appear after olddefconfig, and --check
# must refuse a config where they are missing.
if python3 "$ROOT/kernel/configure_steamdeck.py" --check "$tmp/out.config" >"$tmp/unresolved.txt" 2>&1; then
  echo "FAIL: config checker accepted a config without the selected Deck dependencies" >&2
  exit 1
fi
grep -q 'UNRESOLVED CONFIG_SND_SOC_NAU8821' "$tmp/unresolved.txt"
grep -q 'UNRESOLVED CONFIG_RTW88_8822C' "$tmp/unresolved.txt"
# Simulate what olddefconfig derives from the selects, then the check must pass.
cp "$tmp/out.config" "$tmp/resolved.config"
for s in SND_SOC SND_AMD_ACP_CONFIG SND_SOC_NAU8821 SND_SOC_CS35L41_SPI SND_SOC_MAX98388 RTW88_CORE RTW88_8822C I2C_HID_CORE; do
  echo "CONFIG_$s=m" >> "$tmp/resolved.config"
done
echo "CONFIG_INPUT_FF_MEMLESS=y" >> "$tmp/resolved.config"
python3 "$ROOT/kernel/configure_steamdeck.py" --check "$tmp/resolved.config"
# A select that resolves to n (e.g. the pinned kernel's machine driver no longer selects the speaker amp) must fail.
sed 's/^CONFIG_SND_SOC_CS35L41_SPI=m$/# CONFIG_SND_SOC_CS35L41_SPI is not set/' "$tmp/resolved.config" > "$tmp/noamp.config"
if python3 "$ROOT/kernel/configure_steamdeck.py" --check "$tmp/noamp.config" >/dev/null 2>&1; then
  echo "FAIL: config checker accepted an unselected CS35L41 amp driver" >&2
  exit 1
fi
cp "$tmp/resolved.config" "$tmp/broken.config"
sed 's/^CONFIG_SND_SOC_AMD_ACP5x=m$/# CONFIG_SND_SOC_AMD_ACP5x is not set/' "$tmp/broken.config" > "$tmp/broken2.config"
if python3 "$ROOT/kernel/configure_steamdeck.py" --check "$tmp/broken2.config" >/dev/null 2>&1; then
  echo "FAIL: config checker accepted a disabled required symbol" >&2
  exit 1
fi
grep -qx 'CONFIG_DRM=y' "$tmp/out.config"
grep -qx 'CONFIG_DRM_AMD_DC=y' "$tmp/out.config"
grep -qx 'CONFIG_HID=y' "$tmp/out.config"
grep -qx 'CONFIG_HIDRAW=y' "$tmp/out.config"
grep -qx 'CONFIG_INPUT=y' "$tmp/out.config"
grep -qx 'CONFIG_INPUT_EVDEV=y' "$tmp/out.config"
grep -qx 'CONFIG_INPUT_UINPUT=m' "$tmp/out.config"
grep -qx 'CONFIG_I2C=y' "$tmp/out.config"
grep -qx 'CONFIG_I2C_DESIGNWARE_CORE=y' "$tmp/out.config"
grep -qx 'CONFIG_I2C_DESIGNWARE_PLATFORM=y' "$tmp/out.config"
grep -qx 'CONFIG_HID_MULTITOUCH=m' "$tmp/out.config"
grep -qx 'CONFIG_I2C_HID=m' "$tmp/out.config"
grep -qx 'CONFIG_I2C_HID_ACPI=m' "$tmp/out.config"
grep -qx 'CONFIG_MMC=y' "$tmp/out.config"
grep -qx 'CONFIG_MMC_BLOCK=y' "$tmp/out.config"
grep -qx 'CONFIG_MMC_SDHCI=m' "$tmp/out.config"  # stage0 ships sdhci.ko (kernel/stage0_modules.txt)
grep -qx 'CONFIG_MMC_SDHCI_PCI=m' "$tmp/out.config"
grep -qx 'CONFIG_RTW88=m' "$tmp/out.config"
grep -qx 'CONFIG_RTW88_PCI=m' "$tmp/out.config"
grep -qx 'CONFIG_BT=m' "$tmp/out.config"
grep -qx 'CONFIG_BT_HCIBTUSB=m' "$tmp/out.config"
grep -qx 'CONFIG_BT_RTL=m' "$tmp/out.config"
grep -qx 'CONFIG_CFG80211=m' "$tmp/out.config"
grep -qx 'CONFIG_MAC80211=m' "$tmp/out.config"
grep -qx 'CONFIG_USB_XHCI_HCD=y' "$tmp/out.config"
grep -qx 'CONFIG_USB_XHCI_PCI=y' "$tmp/out.config"
grep -qx 'CONFIG_USB_STORAGE=y' "$tmp/out.config"
grep -qx 'CONFIG_USB_UAS=y' "$tmp/out.config"
! grep -q 'CONFIG_USB_TYPEC' "$tmp/out.config"  # no such symbol; TYPEC is the Type-C class
grep -qx 'CONFIG_TYPEC=m' "$tmp/out.config"
grep -qx 'CONFIG_THERMAL=y' "$tmp/out.config"
grep -qx 'CONFIG_HWMON=y' "$tmp/out.config"
grep -qx 'CONFIG_POWER_SUPPLY=y' "$tmp/out.config"
grep -qx 'CONFIG_AMD_PMC=m' "$tmp/out.config"
grep -qx 'CONFIG_ACPI_BATTERY=y' "$tmp/out.config"
grep -qx 'CONFIG_ACPI_BUTTON=y' "$tmp/out.config"
grep -qx 'CONFIG_PM=y' "$tmp/out.config"
grep -qx 'CONFIG_PM_SLEEP=y' "$tmp/out.config"
grep -qx 'CONFIG_SUSPEND=y' "$tmp/out.config"
grep -qx 'CONFIG_FW_LOADER=y' "$tmp/out.config"
grep -qx 'CONFIG_ZRAM=m' "$tmp/out.config"
grep -qx 'CONFIG_ZSTD_COMPRESS=y' "$tmp/out.config"
grep -qx 'CONFIG_LOCALVERSION="-gbos-decklcd"' "$tmp/out.config"
echo "PASS: Deck config overlay preserves unrelated settings and applies driver requests"
