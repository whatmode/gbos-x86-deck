#!/bin/sh
# Stops build.sh (the laptop image) when usb/ holds a Steam Deck LCD kernel build.
#
#   sh steamdeck/guard_laptop_build.sh [USB_DIR]      (USB_DIR defaults to usb)
#
# A GBOS_STEAMDECK_LCD=1 kernel build leaves a -gbos-decklcd kernel in usb/out/BOOTX64.EFI and its module tree in
# usb/modules/lib/modules/<release>-gbos-decklcd. build.sh only recognises the -gbos-whl release: it would treat the
# module tree as missing, delete usb/modules and unpack the laptop release tarball over it (losing the Deck build), and
# then stop because the laptop modules do not match the Deck kernel. There is no Deck image builder yet, so the safe
# answer is to stop before anything in usb/ is changed. Exit 0: no Deck build present; exit 1: Deck build found.
set -eu
U=${1:-usb}
found=
for m in "$U"/modules/lib/modules/*-gbos-decklcd "$U"/modules/lib/modules/*-gbos-decklcd+; do
  [ -d "$m" ] && found="$found module tree ${m##*/};"
done
if [ -f "$U/out/BOOTX64.EFI" ] && grep -aq -- '-gbos-decklcd+\{0,1\} (' "$U/out/BOOTX64.EFI"; then
  found="$found kernel $U/out/BOOTX64.EFI;"
fi
[ -z "$found" ] && exit 0
echo "ERROR: $U/ holds a Steam Deck LCD kernel build (${found# }) and build.sh makes the laptop image only." >&2
echo "       Nothing was changed. Building a Deck image is not supported yet (see steamdeck/README.md); to build the" >&2
echo "       laptop image, rebuild the laptop kernel (sh kernel/build_kernel.sh) or move the Deck build out of $U/." >&2
exit 1
