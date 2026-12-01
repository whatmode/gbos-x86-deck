#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
P="$ROOT/steamdeck/sd_image_preflight.sh"
sh -n "$P"
grep -q 'make_usb_test_image.sh.*--check-only' "$P"
grep -q 'system_a vendor_a product_a system_ext_a system_dlkm_a vendor_dlkm_a' "$P"
grep -q 'super.img' "$P"
grep -q '2 + 1610612736' "$P"
grep -q 'insufficient output filesystem space' "$P"
grep -q 'No image was created' "$P"
grep -q 'sd_image_preflight.sh' "$ROOT/steamdeck/make_sd_test_image.sh"
echo "Steam Deck SD image preflight static tests: PASS"
