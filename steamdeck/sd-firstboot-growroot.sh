#!/bin/sh
# Idempotent first-boot expansion for root-on-microSD ext4. Does not touch other disks.
set -eu
MARKER=${GBOS_SD_IMAGE_MARKER:-/etc/gbos-sd-image}
[ -f "$MARKER" ] || { echo "SD image marker missing; refusing resize" >&2; exit 1; }
ROOT_SRC=$(findmnt -n -o SOURCE /)
ROOT_FS=$(findmnt -n -o FSTYPE /)
[ "$ROOT_FS" = ext4 ] || { echo "Expected ext4 root, got $ROOT_FS" >&2; exit 1; }
ROOT_REAL=$(readlink -f "$ROOT_SRC")
TYPE=$(lsblk -no TYPE "$ROOT_REAL" | head -n1)
PART=$(lsblk -no PARTN "$ROOT_REAL" | head -n1)
PARENT=$(lsblk -no PKNAME "$ROOT_REAL" | head -n1)
case "$PART" in ''|*[!0-9]*) echo "Invalid root partition number: $PART" >&2; exit 1 ;; esac
[ "$TYPE" = "part" ] && [ -n "$PARENT" ] || { echo "Root source is not a recognized disk partition" >&2; exit 1; }
DISK="/dev/$PARENT"
# growpart is idempotent; no disk path is hardcoded.
growpart "$DISK" "$PART"
resize2fs "$ROOT_REAL"
