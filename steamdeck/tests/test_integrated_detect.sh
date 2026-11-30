#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
printf 'Valve\n' > "$tmp/sys_vendor"
printf 'Jupiter\n' > "$tmp/product_name"
printf '1\n' > "$tmp/product_version"
(
  DMI_DIR="$tmp"
  . "$ROOT/tools/detect_hardware.sh"
  detect_host_hardware
  [ "$DETECTED_STEAMDECK_LCD" = 1 ]
  [ "$DETECTED_DEVICE_MODEL" = "Valve Steam Deck LCD" ]
)
echo "PASS: integrated detection identifies Valve Jupiter as Steam Deck LCD"
printf 'Valve\n' > "$tmp/sys_vendor"
printf 'Galileo\n' > "$tmp/product_name"
(
  DMI_DIR="$tmp"
  . "$ROOT/tools/detect_hardware.sh"
  detect_host_hardware
  [ "$DETECTED_STEAMDECK_LCD" = 0 ]
)
echo "PASS: integrated detection rejects OLED/Galileo"
