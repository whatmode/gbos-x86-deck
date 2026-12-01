#!/bin/bash
# EXPERIMENTAL generic systemd-rootfs image builder. Not the GBOS86 Android image architecture.\n# File-only GPT image builder for generic Steam Deck LCD SD experiments.
# Usage: steamdeck/build_sd_image.sh ROOTFS_DIR BOOT_FILES_DIR OUTPUT.img [SIZE_MIB]
set -Eeuo pipefail
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
if [ "$#" -lt 3 ]; then echo "Usage: $0 ROOTFS_DIR BOOT_FILES_DIR OUTPUT.img [SIZE_MIB]" >&2; exit 2; fi
[ "${GBOS_SD_SYSTEMD_EXPERIMENT:-0}" = 1 ] || { echo "This systemd-rootfs image builder is experimental and is not GBOS86 Android. Set GBOS_SD_SYSTEMD_EXPERIMENT=1 to opt in." >&2; exit 2; }\nROOTFS=$1
BOOT_FILES=$2
OUT=$3
SIZE_MIB=8192
if [ "$#" -ge 4 ]; then SIZE_MIB=$4; fi
ESP_MIB=512
die() { echo "build_sd_image.sh: ERROR: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "missing host tool: $1"; }
for cmd in sudo udevadm truncate parted sgdisk losetup mkfs.vfat mkfs.ext4 blkid rsync grub-install mount umount sha256sum tee install; do need "$cmd"; done
[ -d "$ROOTFS" ] || die "rootfs directory missing"
[ -d "$BOOT_FILES" ] || die "boot files directory missing"
[ -f "$BOOT_FILES/vmlinuz" ] || die "boot dir must contain vmlinuz"
[ -f "$BOOT_FILES/initrd.img" ] || die "boot dir must contain initrd.img"
[ -d "$ROOTFS/etc" ] && [ -d "$ROOTFS/usr" ] || die "rootfs is incomplete"
[ -d "$ROOTFS/usr/lib/systemd" ] || [ -d "$ROOTFS/lib/systemd" ] || die "rootfs must be systemd-based"
for binary in growpart resize2fs zramctl swapon modprobe; do
  [ -x "$ROOTFS/usr/bin/$binary" ] || [ -x "$ROOTFS/usr/sbin/$binary" ] || [ -x "$ROOTFS/bin/$binary" ] || [ -x "$ROOTFS/sbin/$binary" ] || die "rootfs missing firstboot dependency: $binary"
done
case "$SIZE_MIB" in ''|*[!0-9]*) die "image size must be integer MiB" ;; esac
[ "$SIZE_MIB" -gt "$((ESP_MIB + 128))" ] || die "image too small"
case "$OUT" in /dev/*) die "output must be a regular file path" ;; esac
[ ! -b "$OUT" ] || die "refusing block-device output"
mkdir -p "$(dirname "$OUT")"
[ ! -e "$OUT" ] || die "output already exists; remove it deliberately first"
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
# Image output is a regular file only; this script never formats a user-selected disk.
truncate -s "$SIZE_MIB"M "$OUT"
parted -s "$OUT" mklabel gpt
parted -s "$OUT" mkpart ESP fat32 1MiB "$ESP_MIB"MiB
parted -s "$OUT" set 1 esp on
parted -s "$OUT" mkpart ROOT ext4 "$ESP_MIB"MiB 100%
sgdisk -v "$OUT"
LOOP=$(sudo losetup --find --show --partscan "$OUT")
sudo udevadm settle
ESP_DEV="$LOOP"p1
ROOT_DEV="$LOOP"p2
[ -b "$ESP_DEV" ] && [ -b "$ROOT_DEV" ] || die "loop partition nodes unavailable"
sudo mkfs.vfat -F 32 -n GBOS_EFI "$ESP_DEV"
sudo mkfs.ext4 -F -L GBOS_ROOT "$ROOT_DEV"
ESP_UUID=$(sudo blkid -s UUID -o value "$ESP_DEV")
ROOT_UUID=$(sudo blkid -s UUID -o value "$ROOT_DEV")
ROOT_PARTUUID=$(sudo blkid -s PARTUUID -o value "$ROOT_DEV")
ESP_PARTUUID=$(sudo blkid -s PARTUUID -o value "$ESP_DEV")
[ -n "$ROOT_PARTUUID" ] && [ -n "$ESP_UUID" ] || die "partition identifiers not available"
sudo mount "$ROOT_DEV" "$MNT_ROOT"; mounted_root=1
sudo mount "$ESP_DEV" "$MNT_ESP"; mounted_esp=1
sudo rsync -aHAX --numeric-ids "$ROOTFS"/ "$MNT_ROOT"/
sudo install -D -m 0644 "$BOOT_FILES/vmlinuz" "$MNT_ESP/vmlinuz"
sudo install -D -m 0644 "$BOOT_FILES/initrd.img" "$MNT_ESP/initrd.img"
sudo install -D -m 0755 "$ROOT/steamdeck/sd-firstboot-growroot.sh" "$MNT_ROOT/usr/local/sbin/gbos-sd-firstboot-growroot"
sudo install -D -m 0755 "$ROOT/steamdeck/gbos-sd-zram.sh" "$MNT_ROOT/usr/local/sbin/gbos-sd-zram"
sudo install -D -m 0644 "$ROOT/steamdeck/gbos-sd-growroot.service" "$MNT_ROOT/etc/systemd/system/gbos-sd-growroot.service"
sudo install -D -m 0644 "$ROOT/steamdeck/gbos-sd-zram.service" "$MNT_ROOT/etc/systemd/system/gbos-sd-zram.service"
sudo touch "$MNT_ROOT/etc/gbos-sd-image"
sudo mkdir -p "$MNT_ROOT/etc/systemd/system/multi-user.target.wants"
sudo ln -sfn ../gbos-sd-growroot.service "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/gbos-sd-growroot.service"
sudo ln -sfn ../gbos-sd-zram.service "$MNT_ROOT/etc/systemd/system/multi-user.target.wants/gbos-sd-zram.service"
sudo tee "$MNT_ROOT/etc/fstab" >/dev/null <<FSTAB
PARTUUID=$ROOT_PARTUUID / ext4 defaults,noatime 0 1
PARTUUID=$ESP_PARTUUID /boot vfat umask=0077 0 2
FSTAB
sudo mkdir -p "$MNT_ESP/EFI/BOOT" "$MNT_ESP/boot/grub"
sudo tee "$MNT_ESP/boot/grub/grub.cfg" >/dev/null <<GRUB
search --no-floppy --fs-uuid --set=boot $ESP_UUID
set timeout=3
set default=0
menuentry 'GBOS Steam Deck LCD (microSD)' {
  linux (\$boot)/vmlinuz root=PARTUUID=$ROOT_PARTUUID rootfstype=ext4 rootwait rw
  initrd (\$boot)/initrd.img
}
GRUB
sudo grub-install --target=x86_64-efi --efi-directory="$MNT_ESP" --boot-directory="$MNT_ESP/boot" --removable --no-nvram --recheck
[ -f "$MNT_ESP/EFI/BOOT/BOOTX64.EFI" ] || die "EFI fallback path missing"
sudo tee "$MNT_ROOT/etc/gbos-sd-image-release" >/dev/null <<MANIFEST
EXPERIMENTAL systemd-rootfs image (not GBOS86 Android)
Root PARTUUID: $ROOT_PARTUUID
EFI PARTUUID: $ESP_PARTUUID
EFI UUID: $ESP_UUID
Root filesystem UUID: $ROOT_UUID
Root: ext4
EFI: FAT32
Fallback: EFI/BOOT/BOOTX64.EFI
Hardware boot-tested: NO
MANIFEST
sudo sync
sudo umount "$MNT_ESP"; mounted_esp=0
sudo umount "$MNT_ROOT"; mounted_root=0
sudo losetup -d "$LOOP"; LOOP=
sgdisk -v "$OUT"
sha256sum "$OUT" | tee "$OUT.sha256"
echo "Raw image created (not hardware-boot-tested): $OUT"
