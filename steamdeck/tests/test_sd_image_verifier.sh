#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
V="$ROOT/steamdeck/verify_sd_image.sh"
sh -n "$V" 2>/dev/null || bash -n "$V"
grep -q 'losetup --find --show --partscan --read-only' "$V"
grep -q 'mount -o ro' "$V"
grep -q 'mount -o ro,noload' "$V"
grep -q 'EFI/BOOT/BOOTX64.EFI' "$V"
grep -q 'root=PARTUUID=' "$V"
grep -q 'fstab root PARTUUID' "$V"
grep -q 'fstab ESP PARTUUID' "$V"
grep -q 'firstboot service structure verified' "$V"
grep -q 'not a physical Steam Deck boot test' "$V"
echo "Steam Deck raw image verifier static tests: PASS"
