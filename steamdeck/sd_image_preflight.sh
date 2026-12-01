#!/bin/sh
# Preflight the architecture-matched Deck LCD SD image build; no image is created.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
OUT=${1:-$ROOT/dist}
U=${GBOS_USB_SOURCE:-$ROOT/usb}
die() { echo "sd_image_preflight.sh: ERROR: $*" >&2; exit 1; }
mkdir -p "$OUT"
for cmd in docker sgdisk mdir mtype sha256sum df stat; do
  command -v "$cmd" >/dev/null 2>&1 || die "host dependency missing: $cmd"
done
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
# Reuse the Deck USB builder's kernel/module/firmware audit, in check-only mode.
sh "$ROOT/steamdeck/make_usb_test_image.sh" --check-only "$TMP"
SUPER_SIZE=
if [ -f "$ROOT/build/super.img" ] && [ -f "$ROOT/build/super.layout" ]; then
  SUPER_SIZE=$(stat -c %s "$ROOT/build/super.img")
elif [ -f "$ROOT/dist/super.img" ] && [ -f "$ROOT/dist/super.layout" ]; then
  SUPER_SIZE=$(stat -c %s "$ROOT/dist/super.img")
else
  PARTS="$ROOT/lapis/parts"
  TOTAL=0
  for n in system_a vendor_a product_a system_ext_a system_dlkm_a vendor_dlkm_a; do
    [ -f "$PARTS/$n.img" ] || die "missing Android partition input: $PARTS/$n.img (or prebuilt build/super.img/dist/super.img + layout)"
    B=$(stat -c %s "$PARTS/$n.img")
    TOTAL=$((TOTAL + B))
  done
  SUPER_SIZE=$((TOTAL + 268435456))
fi
[ "$SUPER_SIZE" -gt 0 ] || die "could not estimate super.img size"
# Staging copy + FAT image plus working overhead. Conservative estimate: 2x super payload + 1.5 GiB.
REQUIRED=$((SUPER_SIZE * 2 + 1610612736))
AVAILABLE_KB=$(df -Pk "$OUT" | awk 'NR==2 {print $4}')
AVAILABLE=$((AVAILABLE_KB * 1024))
if [ "$AVAILABLE" -lt "$REQUIRED" ]; then
  echo "Available bytes: $AVAILABLE" >&2
  echo "Estimated required bytes: $REQUIRED" >&2
  die "insufficient output filesystem space for staging and FAT image"
fi
echo "PASS: Deck kernel/module/firmware audit, Android super payload and build-host tools are ready"
echo "Estimated super.img bytes: $SUPER_SIZE"
echo "Available output bytes: $AVAILABLE (minimum estimated build space: $REQUIRED)"
echo "No image was created (preflight only)"
