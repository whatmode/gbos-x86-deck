#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
S="$ROOT/steamdeck/make_sd_test_image.sh"
sh -n "$S"
grep -q 'make_usb_test_image.sh' "$S"
grep -q 'BOOT_FROM=stick' "$S"
grep -q 'MODE=ask' "$S"
grep -q 'EFI/BOOT/BOOTX64.EFI' "$S"
grep -q 'First sector: 2048' "$S"
grep -q 'First sector: 526336' "$S"
grep -q 'super.img' "$S"
grep -q 'Refusing to overwrite' "$S"
grep -q 'Not boot-tested on physical Steam Deck' "$S"
G="$ROOT/steamdeck/build_sd_image.sh"
grep -q 'GBOS_SD_SYSTEMD_EXPERIMENT' "$G"
grep -q 'not GBOS86 Android' "$G"
echo "Steam Deck Android SD test image wrapper static tests: PASS"
