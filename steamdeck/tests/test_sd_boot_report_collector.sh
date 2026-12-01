#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
S="$ROOT/steamdeck/collect_sd_boot_report.sh"
sh -n "$S"
grep -q 'pci-inventory.txt' "$S"
grep -q 'partitions.txt' "$S"
grep -q 'relevant-mounts.txt' "$S"
grep -q 'GBOS-volume-device.txt' "$S" || grep -q 'gbos-volume-device.txt' "$S"
grep -q 'relevant-dmesg.txt' "$S"
grep -q 'MAC-redacted' "$S"
grep -q 'never copy Android userdata' "$S" || grep -q 'never copy Android userdata' "$S"
grep -q 'gbos-deck-sd-report' "$S"
grep -q 'Review before sharing' "$S"
echo "Steam Deck SD boot report collector static tests: PASS"
