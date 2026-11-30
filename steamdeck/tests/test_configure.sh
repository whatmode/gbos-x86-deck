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
python3 "$ROOT/kernel/configure_steamdeck.py" --check "$tmp/out.config"
grep -qx 'CONFIG_LOCALVERSION="-test"' "$tmp/out.config"
echo "PASS: Deck config overlay preserves unrelated settings and applies driver requests"
