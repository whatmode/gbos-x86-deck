#!/bin/sh
# tools/fw_wanted.py and steamdeck/refresh_firmware.sh --plan against fixture module trees. The fixtures are not real
# modules: they only carry modinfo-style "firmware=" strings, which is all fw_wanted.py reads. Nothing is downloaded.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
FW="$ROOT/tools/fw_wanted.py"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT HUP INT TERM
fail() { echo "FAIL: $*" >&2; exit 1; }

ko() { # path firmware...
  mkdir -p "$(dirname "$1")"
  f=$1; shift
  { printf '\177ELF fixture\000license=GPL\000'; for x in "$@"; do printf 'firmware=%s\000' "$x"; done; } > "$f"
}

REL=6.18.21-gbos-decklcd
M="$T/deck/lib/modules/$REL"
ko "$M/kernel/drivers/net/wireless/realtek/rtw88/rtw88_8822c.ko" rtw88/rtw8822c_fw.bin rtw88/rtw8822c_wow_fw.bin
ko "$M/kernel/drivers/net/wireless/realtek/rtw88/rtw88_8822ce.ko"
ko "$M/kernel/drivers/gpu/drm/amd/amdgpu/amdgpu.ko" amdgpu/vangogh_pfp.bin
ko "$M/kernel/drivers/bluetooth/btusb.ko"
# Compressed module (CONFIG_MODULE_COMPRESS_XZ): read through lzma, not skipped.
ko "$T/btrtl.ko" rtl_bt/rtl8822cu_fw.bin rtl_bt/rtl8822cu_config.bin
mkdir -p "$M/kernel/drivers/bluetooth"
python3 -c 'import lzma,sys; open(sys.argv[2],"wb").write(lzma.compress(open(sys.argv[1],"rb").read()))' "$T/btrtl.ko" "$M/kernel/drivers/bluetooth/btrtl.ko.xz"
ko "$M/kernel/drivers/hid/hid-steam.ko"
ko "$M/kernel/drivers/hid/i2c-hid/i2c-hid-acpi.ko"
ko "$M/kernel/sound/soc/amd/vangogh/snd-pci-acp5x.ko"
ko "$M/kernel/sound/soc/amd/vangogh/snd-soc-acp5x-mach.ko"
# A built-in driver: its firmware request only exists in modules.builtin.modinfo.
printf 'cs_dsp_test.license=GPL\000cs_dsp_test.firmware=cirrus/cs35l41-dsp1-spk-prot.wmfw\000' > "$M/modules.builtin.modinfo"
: > "$M/modules.dep"

# A linux-firmware tree listing and WHENCE: one request is satisfied by a .zst file, one by a WHENCE link, and
# rtw8822c_wow_fw.bin is deliberately absent so it must come back unresolved.
cat > "$T/all.txt" <<'EOF'
rtw88/rtw8822c_fw.bin
amdgpu/vangogh_pfp.bin.zst
rtl_bt/rtl8822cu_fw.bin
rtl_bt/rtl8822cu_config_real.bin
cirrus/cs35l41-dsp1-spk-prot.wmfw
EOF
printf 'Link: rtl_bt/rtl8822cu_config.bin -> rtl8822cu_config_real.bin\n' > "$T/WHENCE"

python3 -I "$FW" "$T/deck" "$T/all.txt" "$T/WHENCE" > "$T/want"
for p in rtw88/rtw8822c_fw.bin amdgpu/vangogh_pfp.bin.zst rtl_bt/rtl8822cu_fw.bin rtl_bt/rtl8822cu_config_real.bin \
         cirrus/cs35l41-dsp1-spk-prot.wmfw; do
  grep -qx "$p" "$T/want" || fail "$p not resolved"
done
echo "PASS: plain, xz-compressed and built-in module requests resolve (file, .zst, WHENCE link)"

python3 -I "$FW" "$T/deck" "$T/all.txt" "$T/WHENCE" --unresolved > "$T/unres"
[ "$(cat "$T/unres")" = rtw88/rtw8822c_wow_fw.bin ] || fail "unresolved list: $(cat "$T/unres")"
echo "PASS: a request missing from linux-firmware is reported, not guessed"

python3 -I "$FW" "$T/deck" "$T/all.txt" "$T/WHENCE" --by-module --module rtw88_8822c --module hid-steam > "$T/by"
grep -qx "$(printf 'rtw88_8822c\trtw88/rtw8822c_wow_fw.bin\tUNRESOLVED')" "$T/by" || fail "by-module UNRESOLVED row"
grep -qx "$(printf 'rtw88_8822c\trtw88/rtw8822c_fw.bin\trtw88/rtw8822c_fw.bin')" "$T/by" || fail "by-module resolved row"
! grep -q amdgpu "$T/by" || fail "--module did not filter"
echo "PASS: --by-module reports per module and '-'/'_' names match"

rc=0; python3 -I "$FW" "$T/deck" --requests --module no_such_mod > "$T/req" || rc=$?
[ "$rc" = 4 ] && grep -qx "$(printf 'no_such_mod\tMISSING-MODULE')" "$T/req" || fail "missing module not reported (rc $rc)"
mkdir -p "$T/none/lib/modules/x"
rc=0; python3 -I "$FW" "$T/none" "$T/all.txt" "$T/WHENCE" --require-modules > /dev/null 2>&1 || rc=$?
[ "$rc" = 3 ] || fail "--require-modules accepted an empty tree (rc $rc)"
[ -z "$(python3 -I "$FW" "$T/none" "$T/all.txt" "$T/WHENCE")" ] || fail "empty tree produced firmware"
echo "PASS: missing modules and an empty tree fail when required"

# refresh_firmware.sh --plan: checks the tree, downloads nothing.
expect_plan() { # want_rc label tree
  rc=0; GBOS_USB_MODULES="$3" sh "$ROOT/steamdeck/refresh_firmware.sh" --plan "$T/w" > "$T/plan" 2>&1 || rc=$?
  [ "$rc" = "$1" ] || { cat "$T/plan" >&2; fail "$2 (exit $rc, wanted $1)"; }
  echo "PASS: $2"
}
expect_plan 0 "refresh --plan accepts a complete Deck tree" "$T/deck"
grep -q "Deck module tree: $REL" "$T/plan" && grep -q 'nothing downloaded' "$T/plan" || fail "plan output"
[ ! -e "$T/w/linux-firmware" ] && [ ! -e "$T/w/all.txt" ] || fail "--plan fetched something"
grep -qx "$(printf 'rtw88_8822c\trtw88/rtw8822c_wow_fw.bin')" "$T/w/steamdeck-firmware-requests.tsv" || fail "requests file"

mkdir -p "$T/whl/lib/modules/6.18.21-gbos-whl" && : > "$T/whl/lib/modules/6.18.21-gbos-whl/modules.dep"
expect_plan 1 "refresh rejects a laptop -gbos-whl tree" "$T/whl"
cp -a "$T/deck" "$T/two" && mkdir -p "$T/two/lib/modules/6.18.21-gbos-whl"
expect_plan 1 "refresh rejects a tree with two releases" "$T/two"
cp -a "$T/deck" "$T/nodep" && rm "$T/nodep/lib/modules/$REL/modules.dep"
expect_plan 1 "refresh rejects a tree without modules.dep" "$T/nodep"
cp -a "$T/deck" "$T/nowifi" && rm "$T/nowifi/lib/modules/$REL/kernel/drivers/net/wireless/realtek/rtw88/rtw88_8822c.ko"
expect_plan 1 "refresh rejects a tree without the RTL8822C driver" "$T/nowifi"
grep -q 'rtw88_8822c' "$T/plan" || fail "missing module not named"
expect_plan 1 "refresh rejects a missing tree" "$T/absent"
