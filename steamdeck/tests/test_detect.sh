#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")" && pwd)

run_case() {
  vendor=$1 product=$2 version=$3 expected=$4
  d=$(mktemp -d)
  printf '%s\n' "$vendor" > "$d/sys_vendor"
  printf '%s\n' "$product" > "$d/product_name"
  printf '%s\n' "$version" > "$d/product_version"

  # Source the helper in this shell so the fixture directory is unambiguous
  # and the test exercises the same public function used by integration.
  GBSD_DMI_DIR=$d
  . "$ROOT/../detect.sh"
  if gbos_is_steamdeck_lcd; then result=match; else result=no-match; fi

  rm -rf "$d"
  [ "$result" = "$expected" ] || {
    echo "FAIL: $vendor / $product -> $result (expected $expected)"
    exit 1
  }
  echo "PASS: $vendor / $product -> $result"
}

run_case Valve Jupiter 1 match
run_case Valve Galileo 1 no-match
run_case OtherVendor Jupiter 1 no-match
run_case Valve "Steam Deck OLED" 1 no-match
echo "All Steam Deck DMI detection tests passed."
