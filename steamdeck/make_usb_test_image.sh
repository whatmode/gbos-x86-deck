#!/bin/sh
# Steam Deck LCD: build a USB *test* image file from a GBOS_STEAMDECK_LCD=1 kernel build in usb/.
#
#   sh steamdeck/make_usb_test_image.sh [--check-only] [OUT_DIR]      (OUT_DIR defaults to dist/)
#
# It writes an image FILE only. It never opens, partitions or writes a block device, and it is separate from
# tools/install_dualboot.sh (which writes disks and refuses Deck builds). Writing the file to a USB stick is the user's step.
#
# What makes it a test image rather than an installer:
#   - gbos.cfg on the image has BOOT_FROM=stick: stage0 then always runs live from the stick (menu choice 1) and never
#     shows the menu, so option 2 (install/update on the internal disk) is never offered. MODE stays ask, because
#     tools/make_gbos86_image.sh rewrites any other MODE to install.
#   - gbos/install.sh (the installer/updater that writes the internal disk) is left off the image. Should MODE=install
#     ever be reached, stage0 stops with "MODE=install but gbos/install.sh is missing" instead of installing.
#   - The Windows boot-menu helper (Add-gbOS-to-Windows-BootMenu.bat) is left off too.
#   The Deck's SteamOS disk carries no GBOSSYS label, so stage0's "boot the installed gbOS86" path has nothing to pick.
#
# Before anything is staged it checks, and stops on any failure:
#   - usb/out/BOOTX64.EFI is a -gbos-decklcd kernel, and its embedded config passes kernel/configure_steamdeck.py --check
#   - usb/modules/lib/modules holds exactly that one release, depmod'ed, with a gbos-build-id that matches the kernel
#     and module tree (kernel/module_build_id.sh)
#   - the Deck firmware report (build/dl/steamdeck-firmware-report.tsv, from steamdeck/refresh_firmware.sh) is newer than
#     the module build; every amdgpu/vangogh_* and rtw88/rtw8822c_* request in it is resolved and the file is in
#     usb/firmware (GBOS_DECK_ALLOW_UNRESOLVED_FW=1 accepts a gap); other UNRESOLVED names are listed as notes
# --check-only runs these checks and stops.
#
# A built image is not a tested one: nothing here proves the Deck boots, or that display, input, audio or Wi-Fi work.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
U=${GBOS_USB_SOURCE:-$ROOT/usb}
REPORT=${GBOS_DECK_FW_REPORT:-$ROOT/build/dl/steamdeck-firmware-report.tsv}
CHECK_ONLY=0
OUT=$ROOT/dist
while [ $# -gt 0 ]; do
  case "$1" in
    --check-only) CHECK_ONLY=1 ;;
    -h|--help) sed -n '2,26p' "$0"; exit 0 ;;
    /dev/*) echo "steamdeck/make_usb_test_image.sh: $1 is a device; this script only writes an image file" >&2; exit 2 ;;
    -*) echo "steamdeck/make_usb_test_image.sh: unknown option $1" >&2; exit 2 ;;
    *) OUT=$1 ;;
  esac
  shift
done
case "$OUT" in /dev/*) echo "steamdeck/make_usb_test_image.sh: $OUT is a device; this script only writes an image file" >&2; exit 2 ;; esac

die() { echo "steamdeck/make_usb_test_image.sh: $*" >&2; exit 1; }

# 1. The kernel.
K=$U/out/BOOTX64.EFI
[ -f "$K" ] || die "no kernel at $K (build it: GBOS_STEAMDECK_LCD=1 sh kernel/build_kernel.sh)"
KREL=$(grep -a -m1 -o '[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*-gbos-decklcd (' "$K" | sed 's/ ($//' || true)
[ -n "$KREL" ] || die "$K is not a Steam Deck LCD kernel (no -gbos-decklcd release string)"
CFG=$(mktemp "${TMPDIR:-/tmp}/deckcfg.XXXXXX")
STAGE_USB=
cleanup() { rm -f "$CFG"; [ -z "$STAGE_USB" ] || rm -rf "$STAGE_USB"; }
trap cleanup EXIT HUP INT TERM
python3 "$ROOT/tools/extract_ikconfig.py" "$K" > "$CFG" 2>/dev/null || die "cannot read the embedded config of $K (CONFIG_IKCONFIG)"
python3 "$ROOT/kernel/configure_steamdeck.py" --check "$CFG" || die "the kernel's embedded config fails the Deck profile check"

# 2. The module tree.
[ -d "$U/modules/lib/modules" ] || die "no module tree at $U/modules/lib/modules"
set -- "$U"/modules/lib/modules/*
[ -d "$1" ] || die "$U/modules/lib/modules is empty"
[ $# = 1 ] || die "$U/modules/lib/modules holds $# releases ($(ls "$U/modules/lib/modules" | tr '\n' ' ')); expected only $KREL"
MREL=${1##*/}
[ "$MREL" = "$KREL" ] || die "module release $MREL does not match the kernel release $KREL"
MD=$1
[ -f "$MD/modules.dep" ] || die "$MREL has no modules.dep"
[ -f "$MD/gbos-build-id" ] || die "$MREL has no gbos-build-id (not from kernel/build_kernel.sh)"
want_id=$(sh "$ROOT/kernel/module_build_id.sh" "$K" "$MD")
[ "$want_id" = "$(cat "$MD/gbos-build-id")" ] || die "gbos-build-id does not match this kernel and module tree (mixed builds?)"

# 3. The firmware report from steamdeck/refresh_firmware.sh.
[ -f "$REPORT" ] || die "no Deck firmware report at $REPORT (run: sh steamdeck/refresh_firmware.sh)"
[ "$REPORT" -nt "$MD/gbos-build-id" ] || die "$REPORT is older than the module build; rerun sh steamdeck/refresh_firmware.sh"
[ -d "$U/firmware" ] && [ -n "$(ls -A "$U/firmware" 2>/dev/null)" ] || die "$U/firmware is empty"
# Firmware for the Deck's own GPU (Van Gogh) and Wi-Fi (RTL8822C) must be requested, resolved and in usb/firmware.
# Other UNRESOLVED names in the report are for chips the same drivers also serve (the first real report, from the pinned
# 6.18.21 tree, had 16: Aldebaran, Navi12, Sienna Cichlid, Vega10 and similar amdgpu names, and SDIO/UART rtl_bt names):
# they are listed as warnings. GBOS_DECK_ALLOW_UNRESOLVED_FW=1 also accepts a Deck-chip gap, with a warning.
DECK_FW_PREFIXES=${GBOS_DECK_FW_PREFIXES:-"amdgpu/vangogh_ rtw88/rtw8822c_"}
deck_bad=0
for pre in $DECK_FW_PREFIXES; do
  n=$(awk -F'\t' -v p="$pre" 'index($2, p) == 1' "$REPORT" | wc -l | tr -d ' ')
  if [ "$n" = 0 ]; then echo "  no request for $pre* in the report" >&2; deck_bad=1; continue; fi
  for row in $(awk -F'\t' -v p="$pre" 'index($2, p) == 1 {print $2 "=" $3}' "$REPORT"); do
    name=${row%%=*}; src=${row#*=}
    if [ "$src" = UNRESOLVED ]; then echo "  Deck firmware $name is UNRESOLVED" >&2; deck_bad=1
    elif [ ! -s "$U/firmware/$name" ] && [ ! -s "$U/firmware/$name.zst" ] && [ ! -s "$U/firmware/$name.xz" ]; then
      echo "  Deck firmware $name is not in $U/firmware" >&2; deck_bad=1
    fi
  done
done
if [ "$deck_bad" != 0 ]; then
  [ "${GBOS_DECK_ALLOW_UNRESOLVED_FW:-0}" = 1 ] || die "Deck GPU/Wi-Fi firmware is missing (listed above); GBOS_DECK_ALLOW_UNRESOLVED_FW=1 builds anyway"
  echo "WARNING: building without all Deck GPU/Wi-Fi firmware (GBOS_DECK_ALLOW_UNRESOLVED_FW=1)"
fi
unres=$(grep -c 'UNRESOLVED$' "$REPORT" || true)
if [ "$unres" != 0 ]; then
  echo "note: $unres firmware request(s) in the report are UNRESOLVED (not Deck GPU/Wi-Fi names unless listed above):"
  grep 'UNRESOLVED$' "$REPORT" | sed 's/^/  /'
fi
echo "Deck build: kernel and modules $KREL, build ID ${want_id%"${want_id#????????????}"}, firmware report $unres unresolved"
[ "$CHECK_ONLY" = 0 ] || { echo "(check only: no image built)"; exit 0; }

# 4. A staged copy of usb/ for this image only: usb/ itself is not changed.
mkdir -p "$ROOT/build"
STAGE_USB=$(mktemp -d "$ROOT/build/deck-usb.XXXXXX")
for e in "$U"/* "$U"/.[!.]*; do
  [ -e "$e" ] || continue
  n=${e##*/}
  case "$n" in install.sh|Add-gbOS-to-Windows-BootMenu.bat|gbos.cfg) continue ;; esac
  # Hard links where the filesystem allows it (no copy of the large payloads), else a copy.
  cp -al "$e" "$STAGE_USB/$n" 2>/dev/null || cp -R "$e" "$STAGE_USB/$n"
done
{
  grep -v '^MODE=\|^BOOT_FROM=' "$U/gbos.cfg"
  echo
  echo '# Steam Deck LCD USB test image (steamdeck/make_usb_test_image.sh): always live from this stick.'
  echo '# No installer on this image (gbos/install.sh is left off), so the internal disk is never offered.'
  echo 'MODE=ask'
  echo 'BOOT_FROM=stick'
} > "$STAGE_USB/gbos.cfg"
[ ! -e "$STAGE_USB/install.sh" ] || die "internal error: install.sh staged"

# 5. The image, with the generic assembler. GBOS_DECK_USB_TEST_IMAGE=1 lets it accept the Deck kernel.
mkdir -p "$OUT"
before=$(ls "$OUT"/gbOS86-*.img 2>/dev/null || true)
GBOS_DECK_USB_TEST_IMAGE=1 GBOS_USB_SOURCE=$STAGE_USB sh "${GBOS_DECK_IMAGE_ASSEMBLER:-$ROOT/tools/make_gbos86_image.sh}" --type standard "$OUT"
IMG=
for f in "$OUT"/gbOS86-[0-9]*.img; do
  [ -f "$f" ] || continue
  case "$before" in *"$f"*) [ "$f" -nt "$CFG" ] || continue ;; esac
  IMG=$f
done
[ -n "$IMG" ] || die "tools/make_gbos86_image.sh did not produce an image in $OUT"
NAME=gbOS86-decklcd-usbtest-$(date +%Y%m%d)
mv -f "$IMG" "$OUT/$NAME.img"
rm -f "$IMG.sha256"
(cd "$OUT" && sha256sum "$NAME.img" > "$NAME.img.sha256" 2>/dev/null || shasum -a 256 "$NAME.img" > "$NAME.img.sha256")

# 6. Read the image back when mtools is here: the installer must be absent and BOOT_FROM=stick present.
if command -v mdir >/dev/null 2>&1 && command -v mtype >/dev/null 2>&1; then
  off=$((1048576 * (1 + 256)))
  mtype -i "$OUT/$NAME.img@@$off" ::/gbos/gbos.cfg | grep -qx 'BOOT_FROM=stick' || die "image check: gbos.cfg on the image lacks BOOT_FROM=stick"
  ! mdir -i "$OUT/$NAME.img@@$off" ::/gbos/install.sh >/dev/null 2>&1 || die "image check: gbos/install.sh is on the image"
  echo "image check: BOOT_FROM=stick set, no gbos/install.sh"
else
  echo "image check skipped: mtools (mdir, mtype) not installed"
fi
echo "Deck USB test image: $OUT/$NAME.img ($KREL)"
echo "Not tested on a Deck. Boot it from USB only; it carries no installer."
