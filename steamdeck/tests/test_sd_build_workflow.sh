#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
W="$ROOT/.github/workflows/steamdeck-sd-image-build.yml"
grep -q 'workflow_dispatch:' "$W"
grep -q 'runs-on: \[self-hosted, linux, x64\]' "$W"
grep -q 'PAYLOAD_ROOT/usb/out/BOOTX64.EFI' "$W"
grep -q 'steamdeck-firmware-report.tsv' "$W"
grep -q 'sd_image_preflight.sh' "$W"
grep -q 'make_sd_test_image.sh' "$W"
grep -q 'upload-artifact@v4' "$W"
grep -q 'Hardware boot-tested: NO' "$ROOT/steamdeck/write_sd_image_manifest.sh"
echo "Self-hosted microSD image build workflow static tests: PASS"
