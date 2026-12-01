#!/bin/sh
# Read-only audit for the GBOS86 Android-stage0 Deck microSD raw image.
# Usage: steamdeck/verify_sd_android_image.sh IMAGE.img
set -eu
die() { echo "verify_sd_android_image.sh: ERROR: $*" >&2; exit 1; }
[ "$#" -eq 1 ] || die "Usage: $0 IMAGE.img"
IMG=$1
[ -f "$IMG" ] || die "input must be a regular image file"
[ ! -b "$IMG" ] || die "block-device inputs are not accepted"
for cmd in sgdisk mdir mtype mcopy file sha256sum grep; do command -v "$cmd" >/dev/null 2>&1 || die "missing tool: $cmd"; done
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
sgdisk -v "$IMG" || die "GPT check failed"
P1=$(sgdisk -i 1 "$IMG")
P2=$(sgdisk -i 2 "$IMG")
echo "$P1" | grep -q 'First sector: 2048' || die "unexpected ESP starting sector"
echo "$P1" | grep -q 'Last sector: 526335' || die "unexpected ESP size"
echo "$P2" | grep -q 'First sector: 526336' || die "unexpected GBOS partition start"
ESP_OFFSET=1048576
GBOS_OFFSET=269484032
EFI="$IMG@@$ESP_OFFSET"
GBOS="$IMG@@$GBOS_OFFSET"
mdir -i "$EFI" ::/EFI/BOOT/BOOTX64.EFI >/dev/null || die "EFI fallback path missing"
ESP_INFO=$(mdir -i "$EFI" ::/ 2>&1)
echo "$ESP_INFO" | grep -qi "is EFI" || die "ESP volume label is not EFI"
mcopy -i "$EFI" ::/EFI/BOOT/BOOTX64.EFI "$TMP/BOOTX64.EFI"
file "$TMP/BOOTX64.EFI" | grep -qi "PE32.*EFI" || die "fallback is not an EFI application"
mdir -i "$GBOS" ::/gbos/gbos.cfg >/dev/null || die "gbos.cfg missing from GBOS volume"
GBOS_INFO=$(mdir -i "$GBOS" ::/ 2>&1)
echo "$GBOS_INFO" | grep -qi "is GBOS" || die "payload volume label is not GBOS"
mtype -i "$GBOS" ::/gbos/gbos.cfg | grep -qx 'BOOT_FROM=stick' || die "boot config does not force live boot from volume"
mtype -i "$GBOS" ::/gbos/gbos.cfg | grep -qx 'MODE=ask' || die "boot config mode mismatch"
mdir -i "$GBOS" ::/gbos/super.img >/dev/null || die "Android super.img missing"
! mdir -i "$GBOS" ::/gbos/install.sh >/dev/null 2>&1 || die "installer is present in the SD live-test payload"
sha256sum "$IMG"
echo "PASS: GPT layout, EFI fallback, GBOS live volume, super.img and installer exclusion verified"
echo "NOTE: image structure verified only; no Steam Deck hardware boot has been performed"
