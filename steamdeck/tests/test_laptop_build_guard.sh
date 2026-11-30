#!/bin/sh
# build.sh must stop, before it can replace usb/modules, when usb/ holds a Steam Deck LCD kernel build.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
G="$ROOT/steamdeck/guard_laptop_build.sh"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT HUP INT TERM

expect() { # want_rc label usb_dir
  rc=0; sh "$G" "$3" >"$T/out" 2>&1 || rc=$?
  [ "$rc" = "$1" ] || { echo "FAIL: $2 (exit $rc, wanted $1)" >&2; cat "$T/out" >&2; exit 1; }
  echo "PASS: $2"
}

# Empty usb/ and a laptop build are left alone.
mkdir -p "$T/empty"
expect 0 "empty usb/ passes" "$T/empty"
mkdir -p "$T/whl/out" "$T/whl/modules/lib/modules/6.18.21-gbos-whl/kernel"
printf 'xx Linux version 6.18.21-gbos-whl (root@x) (clang) #64 SMP xx' > "$T/whl/out/BOOTX64.EFI"
expect 0 "laptop -gbos-whl build passes" "$T/whl"

# A Deck module tree alone, a Deck kernel alone, or both stop the build.
mkdir -p "$T/mods/modules/lib/modules/6.18.21-gbos-decklcd/kernel"
expect 1 "Deck module tree stops build.sh" "$T/mods"
grep -q 'module tree 6.18.21-gbos-decklcd' "$T/out"
mkdir -p "$T/kern/out"
printf 'xx Linux version 6.18.21-gbos-decklcd (root@x) (clang) #1 SMP xx' > "$T/kern/out/BOOTX64.EFI"
expect 1 "Deck kernel stops build.sh" "$T/kern"
grep -q 'Nothing was changed' "$T/out"
# The guard itself never modifies usb/.
[ -d "$T/mods/modules/lib/modules/6.18.21-gbos-decklcd/kernel" ]

# build.sh runs the guard before anything is downloaded or usb/modules is replaced.
guard_line=$(grep -n 'sh steamdeck/guard_laptop_build.sh usb' "$ROOT/build.sh" | head -1 | cut -d: -f1)
rm_line=$(grep -n 'rm -rf usb/modules' "$ROOT/build.sh" | head -1 | cut -d: -f1)
need_line=$(grep -n '^NEED=""' "$ROOT/build.sh" | head -1 | cut -d: -f1)
[ -n "$guard_line" ] && [ -n "$rm_line" ] && [ -n "$need_line" ] || { echo "FAIL: build.sh guard/rm/NEED lines not found" >&2; exit 1; }
[ "$guard_line" -lt "$need_line" ] && [ "$guard_line" -lt "$rm_line" ] || { echo "FAIL: guard runs too late in build.sh" >&2; exit 1; }
echo "PASS: build.sh guards a Deck build before it touches usb/modules"
