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
grep -q 'realpath -m' "$S"
grep -q 'Refusing unsafe output directory' "$S"
if sh "$S" /dev/gbos-sd-image-test-output >/dev/null 2>&1; then
  echo "FAIL: wrapper accepted /dev output" >&2
  exit 1
fi
if sh "$S" / >/dev/null 2>&1; then
  echo "FAIL: wrapper accepted filesystem root output" >&2
  exit 1
fi
grep -qi 'not boot-tested on physical Steam Deck' "$S"
G="$ROOT/steamdeck/build_sd_image.sh"
grep -q 'GBOS_SD_SYSTEMD_EXPERIMENT' "$G"
grep -q 'not GBOS86 Android' "$G"
MODULES="$ROOT/kernel/stage0_modules.txt"
STAGE0="$ROOT/usb/stage0_init.sh"
grep -qx "kernel/drivers/mmc/host/sdhci.ko" "$MODULES"
grep -qx "kernel/drivers/mmc/host/sdhci-pci.ko" "$MODULES"
grep -q "modprobe -q sdhci-pci" "$STAGE0"
echo "Steam Deck Android SD test image wrapper and early SDHCI checks: PASS"
