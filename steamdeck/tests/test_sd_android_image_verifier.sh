#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
V="$ROOT/steamdeck/verify_sd_android_image.sh"
sh -n "$V"
grep -q 'sgdisk -v' "$V"
grep -q 'First sector: 2048' "$V"
grep -q 'First sector: 526336' "$V"
grep -q 'EFI/BOOT/BOOTX64.EFI' "$V"
grep -q 'BOOT_FROM=stick' "$V"
grep -q 'MODE=ask' "$V"
grep -q 'super.img' "$V"
grep -q 'installer is present' "$V"
grep -qi 'no Steam Deck hardware boot' "$V"
grep -q 'verify_sd_android_image.sh' "$ROOT/steamdeck/make_sd_test_image.sh"
echo "GBOS Android SD image verifier static tests: PASS"
