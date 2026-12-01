#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
SCRIPT="$ROOT/steamdeck/build_sd_image.sh"
sh -n "$SCRIPT" 2>/dev/null || bash -n "$SCRIPT"
# Safety gates: only regular-file outputs, refuse existing images, require real rootfs and boot artifacts.
grep -q 'case "$OUT" in /dev/' "$SCRIPT"
grep -q '\[ ! -b "$OUT" \]' "$SCRIPT"
grep -q '\[ ! -e "$OUT" \]' "$SCRIPT"
grep -q 'mklabel gpt' "$SCRIPT"
grep -q 'mkpart ESP fat32' "$SCRIPT"
grep -q 'set 1 esp on' "$SCRIPT"
grep -q 'mkpart ROOT ext4' "$SCRIPT"
grep -q 'root=PARTUUID=' "$SCRIPT"
grep -q 'rootwait rw' "$SCRIPT"
grep -q 'grub-install.*--removable --no-nvram' "$SCRIPT"
grep -q 'EFI/BOOT/BOOTX64.EFI' "$SCRIPT"
grep -q 'Hardware boot-tested: NO' "$SCRIPT"
echo "Steam Deck raw image builder static safety tests: PASS"
