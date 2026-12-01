#!/bin/sh
# Create 25% RAM zram swap, capped at 4 GiB; no SD-backed swapfile.
set -eu
if ! command -v zramctl >/dev/null 2>&1; then
  echo "zramctl missing; install util-linux" >&2
  exit 1
fi
if swapon --show=NAME --noheadings | grep -q '/dev/zram'; then exit 0; fi
RAM_KB=$(awk '/MemTotal:/ {print $2}' /proc/meminfo)
SIZE=$((RAM_KB / 4 * 1024))
MAX=$((4 * 1024 * 1024 * 1024))
[ "$SIZE" -le "$MAX" ] || SIZE=$MAX
modprobe zram
ZRAM_DEV=$(zramctl --find --size "$SIZE" --algorithm zstd)
[ -n "$ZRAM_DEV" ] || { echo "zramctl did not return a device" >&2; exit 1; }
mkswap "$ZRAM_DEV"
swapon --priority 100 "$ZRAM_DEV"
