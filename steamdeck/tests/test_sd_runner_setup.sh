#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
S="$ROOT/steamdeck/setup_sd_build_runner.sh"
bash -n "$S"
grep -q 'MODE=check' "$S"
grep -q 'apt-get install -y' "$S"
grep -q 'docker info' "$S"
grep -q 'root-equivalent access' "$S"
grep -q 'Payload must contain usb/' "$S"
echo "Self-hosted runner setup helper static tests: PASS"
