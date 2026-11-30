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
python3 "$ROOT/kernel/configure_steamdeck.py" --check "$tmp/out.config"
cp "$tmp/out.config" "$tmp/broken.config"
sed 's/^CONFIG_SND_SOC_AMD_ACP5x=m$/# CONFIG_SND_SOC_AMD_ACP5x is not set/' "$tmp/broken.config" > "$tmp/broken2.config"
if python3 "$ROOT/kernel/configure_steamdeck.py" --check "$tmp/broken2.config" >/dev/null 2>&1; then
  echo "FAIL: config checker accepted a disabled required symbol" >&2
  exit 1
fi
grep -qx 'CONFIG_LOCALVERSION="-gbos-decklcd"' "$tmp/out.config"
echo "PASS: Deck config overlay preserves unrelated settings and applies driver requests"
