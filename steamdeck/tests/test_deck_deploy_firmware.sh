#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT HUP INT TERM
mkdir -p "$T/repo/tools" "$T/repo/usb/modules/lib/modules/6.18.21-gbos-decklcd" \
  "$T/repo/usb/firmware/amd" "$T/vol/gbos/firmware/amd"
cp "$ROOT/tools/deploy_stick.sh" "$T/repo/tools/deploy_stick.sh"
echo build-123 > "$T/repo/usb/modules/lib/modules/6.18.21-gbos-decklcd/gbos-build-id"
echo new-vangogh-firmware > "$T/repo/usb/firmware/amd/test.bin"
echo old-firmware > "$T/vol/gbos/firmware/amd/test.bin"
echo 'seq 202611302200' > "$T/vol/gbos/system.manifest"

# A published set must be protected; the Deck firmware difference is included in the dry-run list.
rc=0
sh "$T/repo/tools/deploy_stick.sh" --no-eject "$T/vol" > "$T/refused" 2>&1 || rc=$?
[ "$rc" = 2 ] || { cat "$T/refused"; echo "FAIL: expected update-set refusal"; exit 1; }
grep -q 'firmware/amd/test.bin' "$T/refused" || { cat "$T/refused"; echo "FAIL: firmware difference not reported"; exit 1; }
[ "$(cat "$T/vol/gbos/firmware/amd/test.bin")" = old-firmware ] || { echo "FAIL: protected firmware was overwritten"; exit 1; }

# Explicit override deploys the refreshed Deck firmware.
sh "$T/repo/tools/deploy_stick.sh" --no-eject --over-set "$T/vol" > "$T/deployed" 2>&1 || {
  cat "$T/deployed"; echo "FAIL: Deck firmware deployment failed"; exit 1;
}
[ "$(cat "$T/vol/gbos/firmware/amd/test.bin")" = new-vangogh-firmware ] || { echo "FAIL: Deck firmware not copied"; exit 1; }
[ ! -f "$T/vol/gbos/system.manifest" ] || { echo "FAIL: stale update manifest retained"; exit 1; }
echo "PASS: Deck firmware is synchronized and published update sets remain protected"
