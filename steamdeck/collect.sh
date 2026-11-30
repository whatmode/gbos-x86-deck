#!/bin/sh
# Read-only inventory for Steam Deck LCD porting. No changes, module loading, or installs.
set -u
echo "=== gbOS86 Steam Deck LCD diagnostic inventory ==="
echo "=== DMI ==="
for f in sys_vendor product_name product_version board_name board_version bios_version; do
  p="/sys/class/dmi/id/$f"
  [ -r "$p" ] && printf '%s: %s\n' "$f" "$(cat "$p" 2>/dev/null)"
done
echo "=== Kernel ==="
uname -a
echo "=== PCI devices ==="
if command -v lspci >/dev/null 2>&1; then lspci -nnk; else echo "lspci unavailable"; fi
echo "=== USB devices ==="
if command -v lsusb >/dev/null 2>&1; then lsusb; else echo "lsusb unavailable"; fi
echo "=== Input devices ==="
for f in /sys/class/input/input*/name; do [ -r "$f" ] && printf '%s: %s\n' "$f" "$(cat "$f")"; done
echo "=== DRM ==="
for f in /sys/class/drm/card*/device/vendor /sys/class/drm/card*/device/device /sys/class/drm/card*/device/driver; do
  [ -e "$f" ] && printf '%s: %s\n' "$f" "$(readlink -f "$f" 2>/dev/null || cat "$f" 2>/dev/null)"
done
echo "=== Audio ==="
if command -v aplay >/dev/null 2>&1; then aplay -l; else echo "aplay unavailable"; fi
echo "=== Firmware status ==="
dmesg 2>/dev/null | grep -iE 'firmware|amdgpu|acp|steam|hid' | tail -n 150
