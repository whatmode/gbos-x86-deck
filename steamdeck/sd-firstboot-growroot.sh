#!/bin/sh
# Idempotent first-boot expansion for root-on-microSD ext4. Does not touch other disks.
set -eu
ROOT_SRC=$(findmnt -n -o SOURCE /)
ROOT_FS=$(findmnt -n -o FSTYPE /)
[ "$ROOT_FS" = ext4 ] || { echo "Expected ext4 root, got $ROOT_FS" >&2; exit 1; }
ROOT_REAL=$(readlink -f "$ROOT_SRC")
PART=$(lsblk -no PARTNUM "$ROOT_REAL" | head -n1)
PARENT=$(lsblk -no PKNAME "$ROOT_REAL" | head -n1)
[ -n "$PART" ] && [ -n "$PARENT" ] || { echo "Cannot identify root partition parent/number" >&2; exit 1; }
DISK="/dev/$PARENT"
# growpart is idempotent; no disk path is hardcoded.
growpart "$DISK" "$PART"
resize2fs "$ROOT_REAL"
