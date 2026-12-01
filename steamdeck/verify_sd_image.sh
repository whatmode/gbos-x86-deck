#!/bin/bash
# Read-only structural audit of a raw GBOS Steam Deck LCD SD image.
# Usage: steamdeck/verify_sd_image.sh IMAGE.img
set -Eeuo pipefail
die() { echo "verify_sd_image.sh: ERROR: $*" >&2; exit 1; }
[ "$#" -eq 1 ] || die "Usage: $0 IMAGE.img"
IMG=$1
[ -f "$IMG" ] || die "image must be a regular file"
[ ! -b "$IMG" ] || die "block-device inputs are not accepted"
for cmd in sudo sgdisk losetup udevadm blkid mount umount grep head file sha256sum; do
  command -v "$cmd" >/dev/null 2>&1 || die "missing host tool: $cmd"
done
sgdisk -v "$IMG" || die "GPT verification failed"
TMP=$(mktemp -d)
LOOP=
MNT_ESP="$TMP/esp"
MNT_ROOT="$TMP/root"
mkdir -p "$MNT_ESP" "$MNT_ROOT"
mounted_esp=0
mounted_root=0
cleanup() {
  set +e
  if [ "$mounted_root" = 1 ]; then sudo umount "$MNT_ROOT"; fi
  if [ "$mounted_esp" = 1 ]; then sudo umount "$MNT_ESP"; fi
  if [ -n "$LOOP" ]; then sudo losetup -d "$LOOP"; fi
  rm -rf "$TMP"
}
trap cleanup EXIT INT TERM
LOOP=$(sudo losetup --find --show --partscan --read-only "$IMG")
sudo udevadm settle
ESP="$LOOP"p1
ROOT="$LOOP"p2
[ -b "$ESP" ] && [ -b "$ROOT" ] || die "GPT partitions not available"
ESP_TYPE=$(sudo blkid -s TYPE -o value "$ESP")
ROOT_TYPE=$(sudo blkid -s TYPE -o value "$ROOT")
[ "$ESP_TYPE" = vfat ] || die "partition 1 is not FAT/VFAT"
[ "$ROOT_TYPE" = ext4 ] || die "partition 2 is not ext4"
ROOT_PARTUUID=$(sudo blkid -s PARTUUID -o value "$ROOT")
ESP_UUID=$(sudo blkid -s UUID -o value "$ESP")
ESP_PARTUUID=$(sudo blkid -s PARTUUID -o value "$ESP")
[ -n "$ROOT_PARTUUID" ] && [ -n "$ESP_UUID" ] && [ -n "$ESP_PARTUUID" ] || die "partition IDs unavailable"
sudo mount -o ro "$ESP" "$MNT_ESP"; mounted_esp=1
sudo mount -o ro,noload "$ROOT" "$MNT_ROOT"; mounted_root=1
EFI="$MNT_ESP/EFI/BOOT/BOOTX64.EFI"
[ -f "$EFI" ] || die "UEFI removable fallback executable missing"
[ "$(head -c 2 "$EFI")" = "MZ" ] || die "fallback EFI does not have PE/COFF MZ signature"
file "$EFI" | grep -qi "PE32.*EFI" || die "fallback file is not recognized as an EFI application"
GRUBCFG="$MNT_ESP/boot/grub/grub.cfg"
[ -f "$GRUBCFG" ] || die "GRUB config missing"
grep -q "root=PARTUUID=$ROOT_PARTUUID" "$GRUBCFG" || die "GRUB root PARTUUID does not match root partition"
FSTAB="$MNT_ROOT/etc/fstab"
[ -f "$FSTAB" ] || die "rootfs fstab missing"
grep -q "^PARTUUID=$ROOT_PARTUUID / ext4 " "$FSTAB" || die "fstab root PARTUUID does not match"
grep -q "^PARTUUID=$ESP_PARTUUID /boot vfat " "$FSTAB" || die "fstab ESP PARTUUID does not match"
sudo test -f "$MNT_ROOT/etc/gbos-sd-image"
sudo test -f "$MNT_ROOT/usr/local/sbin/gbos-sd-firstboot-growroot"
sudo test -f "$MNT_ROOT/usr/local/sbin/gbos-sd-zram"
sudo test -f "$MNT_ROOT/etc/systemd/system/gbos-sd-growroot.service"
sudo test -f "$MNT_ROOT/etc/systemd/system/gbos-sd-zram.service"
sudo test -L "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/gbos-sd-growroot.service"
sudo test -L "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/gbos-sd-zram.service"
sudo test -f "$MNT_ROOT/etc/gbos-sd-image-release"
sha256sum "$IMG"
echo "PASS: GPT, ESP fallback, root PARTUUID, fstab and firstboot service structure verified"
echo "NOTE: structural verification is not a physical Steam Deck boot test"
