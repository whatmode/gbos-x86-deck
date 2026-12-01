#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
M="$ROOT/steamdeck/write_sd_image_manifest.sh"
sh -n "$M"
grep -q 'SHA256:' "$M"
grep -q 'Source commit:' "$M"
grep -q 'Deck kernel release:' "$M"
grep -q 'Build timestamp UTC:' "$M"
grep -q 'Internal installer: excluded' "$M"
grep -q 'Hardware boot-tested: NO' "$M"
grep -q 'write_sd_image_manifest.sh' "$ROOT/steamdeck/make_sd_test_image.sh"
echo "Steam Deck SD image manifest static tests: PASS"
