#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
mkdir -p "$TMP/bin"
LOG="$TMP/calls"
export LOG

cat > "$TMP/bin/swapon" <<'STUB'
#!/bin/sh
if [ "$1" = "--show=NAME" ]; then
  if [ "${ZRAM_ACTIVE:-0}" = 1 ]; then echo /dev/zram7; fi
  exit 0
fi
echo "swapon $*" >> "$LOG"
STUB
cat > "$TMP/bin/modprobe" <<'STUB'
#!/bin/sh
echo "modprobe $*" >> "$LOG"
STUB
cat > "$TMP/bin/zramctl" <<'STUB'
#!/bin/sh
echo "zramctl $*" >> "$LOG"
echo /dev/zram7
STUB
cat > "$TMP/bin/mkswap" <<'STUB'
#!/bin/sh
echo "mkswap $*" >> "$LOG"
STUB
chmod +x "$TMP/bin/"*
PATH="$TMP/bin:$PATH"
export PATH

# New allocation must use the device returned by zramctl, not hard-coded zram0.
sh "$ROOT/steamdeck/gbos-sd-zram.sh"
grep -q '^zramctl --find --size .* --algorithm zstd$' "$LOG"
grep -q '^mkswap /dev/zram7$' "$LOG"
grep -q '^swapon --priority 100 /dev/zram7$' "$LOG"

# Active zram should make the script idempotent and avoid another allocation.
: > "$LOG"
ZRAM_ACTIVE=1 sh "$ROOT/steamdeck/gbos-sd-zram.sh"
[ ! -s "$LOG" ]

# Static guards for resize script's safety checks and dynamic identifiers.
GROW="$ROOT/steamdeck/sd-firstboot-growroot.sh"
grep -q '/etc/gbos-sd-image' "$GROW"
grep -q 'findmnt -n -o SOURCE /' "$GROW"
grep -q 'lsblk -no TYPE' "$GROW"
grep -q 'lsblk -no PARTN' "$GROW"
grep -q 'growpart "$DISK" "$PART"' "$GROW"
grep -q 'resize2fs "$ROOT_REAL"' "$GROW"
sh -n "$ROOT/steamdeck/gbos-sd-zram.sh"
sh -n "$GROW"

echo "Steam Deck SD firstboot service tests: PASS"
