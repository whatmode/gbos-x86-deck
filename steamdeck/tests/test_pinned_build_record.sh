#!/bin/sh
# The recorded config and firmware report from the first pinned Deck build (steamdeck/reports/) still agree with the
# Deck profile check and the USB test image's firmware gate. Reads committed text only; builds nothing.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
R="$ROOT/steamdeck/reports"
CFG="$R/config-6.18.21-gbos-decklcd"
REP="$R/firmware-report-6.18.21-gbos-decklcd.tsv"

python3 "$ROOT/kernel/configure_steamdeck.py" --check "$CFG"
grep -qx 'CONFIG_LOCALVERSION="-gbos-decklcd"' "$CFG"
! grep -q 'CONFIG_USB_TYPEC' "$CFG"
grep -qx 'CONFIG_MMC_SDHCI=m' "$CFG"   # stage0 ships sdhci.ko

# Report rows: module, requested name, linux-firmware path or UNRESOLVED.
awk -F'\t' 'NF != 3 { print "bad row " NR ": " $0; bad = 1 } END { exit bad }' "$REP"
for n in asd ce dmcub me mec mec2 pfp rlc sdma toc vcn; do
  grep -qx "amdgpu	amdgpu/vangogh_$n.bin	amdgpu/vangogh_$n.bin" "$REP" || { echo "FAIL: vangogh_$n.bin not resolved" >&2; exit 1; }
done
grep -qx 'rtw88_8822c	rtw88/rtw8822c_fw.bin	rtw88/rtw8822c_fw.bin' "$REP"
grep -qx 'rtw88_8822c	rtw88/rtw8822c_wow_fw.bin	rtw88/rtw8822c_wow_fw.bin' "$REP"
! grep -E '	(amdgpu/vangogh_|rtw88/rtw8822c_)[^	]*	UNRESOLVED$' "$REP" || { echo "FAIL: a Deck GPU/Wi-Fi name is UNRESOLVED" >&2; exit 1; }
[ "$(grep -c 'UNRESOLVED$' "$REP")" = 16 ]

# steamdeck/refresh_firmware.sh makes its WORKDIR absolute before tools/fetch_firmware.sh cd's into it.
grep -q 'W=$(CDPATH= cd -- "$W" && pwd)' "$ROOT/steamdeck/refresh_firmware.sh"
echo "pinned build record checks passed"
