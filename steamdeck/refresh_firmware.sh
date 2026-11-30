#!/bin/sh
# Steam Deck LCD: refresh usb/firmware from the Deck module tree that is already in usb/modules, without rebuilding the kernel.
# kernel/build_kernel.sh calls this after a GBOS_STEAMDECK_LCD=1 build; run it on its own to redo only the firmware step.
#
#   sh steamdeck/refresh_firmware.sh [--plan] [WORKDIR]
#
#   WORKDIR  where the linux-firmware clone and the SOF bundle are kept between runs (default build/dl, git-ignored by the
#            caller's choice; the shallow clone is about 1.5 GB the first time and is reused afterwards).
#   --plan   check the module tree and print what the Deck driver modules request (MODULE_FIRMWARE), then stop.
#            Downloads nothing and writes nothing outside WORKDIR.
#
# Before any download it checks that usb/modules/lib/modules holds exactly one release, that the release is a Deck one
# (-gbos-decklcd), that it was depmod'ed (modules.dep) and that it holds the Deck driver modules the profile asks for.
# After the fetch it writes WORKDIR/steamdeck-firmware-report.tsv: every firmware name those modules request, with the
# linux-firmware path that satisfies it or UNRESOLVED. Unresolved names are reported, not guessed: fix them from real
# module metadata and Deck logs.
#
# Host-side only: a refreshed payload is not a validated one. Firmware loading is proven only by a Deck boot log.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
PLAN=0
if [ "${1:-}" = --plan ]; then PLAN=1; shift; fi
W=${1:-$ROOT/build/dl}
# tools/fetch_firmware.sh cd's into $W/fw and then writes $W/all.txt: a relative WORKDIR (build/dl) broke there.
mkdir -p "$W"
W=$(CDPATH= cd -- "$W" && pwd)
MODS=${GBOS_USB_MODULES:-$ROOT/usb/modules}

# Module base names (as the build installs them) of the Deck drivers whose firmware matters most. A missing one means the
# tree is not from a Deck profile build, or Kconfig dropped the driver: stop rather than ship a payload without it.
# Names as the kernel spells them ('_' for '-'); a driver built in (=y) counts through modules.builtin.modinfo, but only
# when it carries modinfo there, so the kernel.config fragment keeps these as modules.
DECK_MODULES="amdgpu rtw88_8822c rtw88_8822ce btusb btrtl hid_steam i2c_hid_acpi snd_pci_acp5x snd_soc_acp5x_mach"

die() { echo "steamdeck/refresh_firmware.sh: $*" >&2; exit 1; }

[ -d "$MODS/lib/modules" ] || die "no module tree at $MODS/lib/modules (build it: GBOS_STEAMDECK_LCD=1 sh kernel/build_kernel.sh)"
set -- "$MODS"/lib/modules/*
[ -d "$1" ] || die "$MODS/lib/modules is empty"
[ $# = 1 ] || die "$MODS/lib/modules holds $# releases ($(ls "$MODS/lib/modules" | tr '\n' ' ')); expected one Deck release"
REL=${1##*/}
case "$REL" in
  *-gbos-decklcd) ;;
  *) die "module release $REL is not a Steam Deck LCD build (-gbos-decklcd)" ;;
esac
[ -f "$1/modules.dep" ] || die "$REL has no modules.dep (not a modules_install tree)"

mkdir -p "$W"
mod_args=
for m in $DECK_MODULES; do mod_args="$mod_args --module $m"; done
# shellcheck disable=SC2086
if ! python3 -I "$ROOT/tools/fw_wanted.py" "$MODS" --requests --require-modules $mod_args > "$W/steamdeck-firmware-requests.tsv"; then
  grep 'MISSING-MODULE' "$W/steamdeck-firmware-requests.tsv" >&2 || true
  die "the $REL tree lacks Deck driver modules (listed above) or could not be read"
fi
echo "Deck module tree: $REL ($(find "$1" -name '*.ko*' | wc -l | tr -d ' ') modules)"
echo "Deck driver firmware requests (MODULE_FIRMWARE): $(wc -l < "$W/steamdeck-firmware-requests.tsv" | tr -d ' ') in $W/steamdeck-firmware-requests.tsv"
if [ "$PLAN" = 1 ]; then
  cat "$W/steamdeck-firmware-requests.tsv"
  echo "(plan only: nothing downloaded)"
  exit 0
fi

GBOS_FW_REQUIRE_MODULES=1 sh "$ROOT/tools/fetch_firmware.sh" "$W"

# shellcheck disable=SC2086
python3 -I "$ROOT/tools/fw_wanted.py" "$MODS" "$W/all.txt" "$W/WHENCE" --by-module --require-modules $mod_args \
  > "$W/steamdeck-firmware-report.tsv"
unres=$(grep -c 'UNRESOLVED$' "$W/steamdeck-firmware-report.tsv" || true)
echo "Deck firmware report: $W/steamdeck-firmware-report.tsv ($unres unresolved request(s) from the Deck driver modules)"
if [ "$unres" != 0 ]; then
  grep 'UNRESOLVED$' "$W/steamdeck-firmware-report.tsv" | sed 's/^/  /'
fi
echo "All-module unresolved names: $W/unresolved.txt"
