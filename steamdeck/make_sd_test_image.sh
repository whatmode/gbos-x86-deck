#!/bin/sh
# Build the Deck LCD live image in GBOS86's Android stage0 format, intended for microSD testing.
# This reuses the guarded USB live-image assembler; BOOT_FROM=stick keeps live mode and installer omitted.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
OUT=${1:-$ROOT/dist}
command -v realpath >/dev/null 2>&1 || { echo "realpath is required" >&2; exit 1; }
OUT=$(realpath -m "$OUT")
case "$OUT" in /dev|/dev/*|/proc|/proc/*|/sys|/sys/*|/run|/run/*) echo "Refusing unsafe output directory: $OUT" >&2; exit 1 ;; esac
[ "$OUT" != "/" ] || { echo "Refusing filesystem root as output directory" >&2; exit 1; }
mkdir -p "$OUT"
sh "$ROOT/steamdeck/sd_image_preflight.sh" "$OUT"
TMP=$(mktemp -d "$OUT/.deck-sd-build.XXXXXX")
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
sh "$ROOT/steamdeck/make_usb_test_image.sh" "$TMP"
IMG=$(find "$TMP" -maxdepth 1 -type f -name 'gbOS86-decklcd-usbtest-*.img' -print | head -1)
[ -n "$IMG" ] || { echo "No Deck USB test image produced" >&2; exit 1; }
DATE=$(date +%Y%m%d)
FINAL="$OUT/gbOS86-decklcd-sdtest-$DATE.img"
[ ! -e "$FINAL" ] || { echo "Refusing to overwrite $FINAL" >&2; exit 1; }
# Structural checks on the GPT layout and both FAT volumes.
command -v sgdisk >/dev/null 2>&1 || { echo "sgdisk required for SD image verification" >&2; exit 1; }
command -v mdir >/dev/null 2>&1 || { echo "mtools mdir required for SD image verification" >&2; exit 1; }
command -v mtype >/dev/null 2>&1 || { echo "mtools mtype required for SD image verification" >&2; exit 1; }
sgdisk -v "$IMG"
P1=$(sgdisk -i 1 "$IMG")
P2=$(sgdisk -i 2 "$IMG")
echo "$P1" | grep -q 'First sector: 2048' || { echo "Unexpected ESP start sector" >&2; exit 1; }
echo "$P1" | grep -q 'Last sector: 526335' || { echo "Unexpected ESP size/last sector" >&2; exit 1; }
echo "$P2" | grep -q 'First sector: 526336' || { echo "Unexpected GBOS partition start" >&2; exit 1; }
ESP_OFFSET=1048576
GBOS_OFFSET=269484032
mdir -i "$IMG@@$ESP_OFFSET" ::/EFI/BOOT/BOOTX64.EFI >/dev/null
mdir -i "$IMG@@$GBOS_OFFSET" ::/gbos/gbos.cfg >/dev/null
mtype -i "$IMG@@$GBOS_OFFSET" ::/gbos/gbos.cfg | grep -qx 'BOOT_FROM=stick'
mtype -i "$IMG@@$GBOS_OFFSET" ::/gbos/gbos.cfg | grep -qx 'MODE=ask'
! mdir -i "$IMG@@$GBOS_OFFSET" ::/gbos/install.sh >/dev/null 2>&1 || { echo "Installer unexpectedly included in SD test image" >&2; exit 1; }
mdir -i "$IMG@@$GBOS_OFFSET" ::/gbos/super.img >/dev/null
mv "$IMG" "$FINAL"
rm -f "$IMG.sha256"
(cd "$OUT" && sha256sum "$(basename "$FINAL")" > "$(basename "$FINAL").sha256")
sh "$ROOT/steamdeck/verify_sd_android_image.sh" "$FINAL"
sh "$ROOT/steamdeck/write_sd_image_manifest.sh" "$FINAL" "$U/out/BOOTX64.EFI" "$ROOT"
echo "Raw GBOS Deck LCD microSD test image: $FINAL"
echo "Not boot-tested on physical Steam Deck. Use balenaEtcher; preserve SteamOS internal storage."
