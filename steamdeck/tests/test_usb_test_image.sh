#!/bin/sh
# steamdeck/make_usb_test_image.sh and the Deck guard in tools/make_gbos86_image.sh, on fixture trees (no real kernel).
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
M="$ROOT/steamdeck/make_usb_test_image.sh"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT HUP INT TERM
REL=6.18.21-gbos-decklcd

# A config that passes configure_steamdeck.py --check (same recipe as test_configure.sh).
printf 'CONFIG_DRM=y\nCONFIG_LOCALVERSION="-gbos-decklcd"\nCONFIG_IKCONFIG=y\n' > "$T/base.config"
python3 "$ROOT/kernel/configure_steamdeck.py" "$T/base.config" "$T/good.config" >/dev/null
for s in SND_SOC SND_AMD_ACP_CONFIG SND_SOC_NAU8821 SND_SOC_CS35L41_SPI SND_SOC_MAX98388 RTW88_CORE RTW88_8822C I2C_HID_CORE; do
  echo "CONFIG_$s=m" >> "$T/good.config"
done
echo "CONFIG_INPUT_FF_MEMLESS=y" >> "$T/good.config"
python3 "$ROOT/kernel/configure_steamdeck.py" --check "$T/good.config" >/dev/null
sed 's/^CONFIG_RTW88_8822CE=m$/# CONFIG_RTW88_8822CE is not set/' "$T/good.config" > "$T/bad.config"

# fake_kernel OUT CONFIG RELEASE: a blob with the release string and IKCFG_ST + gzip(IKCFG_ST config IKCFG_ED), as extract_ikconfig.py reads.
fake_kernel() {
  python3 - "$1" "$2" "$3" <<'PY'
import gzip, sys
out, cfg, rel = sys.argv[1:]
with open(out, "wb") as f:
    f.write(b"MZ\0\0 Linux version " + rel.encode() + b" (root@fixture) (clang) #1 SMP \0")
    f.write(b"IKCFG_ST" + gzip.compress(b"IKCFG_ST" + open(cfg, "rb").read() + b"IKCFG_ED"))
PY
}

# mk_usb DIR CONFIG KREL MREL: a usb/ tree from a Deck build, with installer files that must not reach the image.
mk_usb() {
  d=$1; mkdir -p "$d/out" "$d/modules/lib/modules/$4/kernel" "$d/firmware/rtw88" "$d/installer"
  fake_kernel "$d/out/BOOTX64.EFI" "$2" "$3"
  echo mod > "$d/modules/lib/modules/$4/kernel/rtw88_8822ce.ko"
  : > "$d/modules/lib/modules/$4/modules.dep"
  mkdir -p "$d/firmware/amdgpu"
  echo fw > "$d/firmware/rtw88/rtw8822c_fw.bin"
  echo fw > "$d/firmware/amdgpu/vangogh_toc.bin"
  echo '#!/bin/sh' > "$d/install.sh"
  echo 'rem' > "$d/Add-gbOS-to-Windows-BootMenu.bat"
  echo hook > "$d/hook.sh"
  printf 'MODE=install\nDENSITY=200\n' > "$d/gbos.cfg"
  sh "$ROOT/kernel/module_build_id.sh" "$d/out/BOOTX64.EFI" "$d/modules/lib/modules/$4" > "$d/modules/lib/modules/$4/gbos-build-id"
}
report() { # FILE [other|deck]: an UNRESOLVED name for another chip, or for the Deck GPU
  printf 'rtw88_8822c\trtw88/rtw8822c_fw.bin\trtw88/rtw8822c_fw.bin\n' > "$1"
  printf 'amdgpu\tamdgpu/vangogh_toc.bin\tamdgpu/vangogh_toc.bin\n' >> "$1"
  case "${2:-}" in
    other) printf 'amdgpu\tamdgpu/navi12_cap.bin\tUNRESOLVED\n' >> "$1" ;;
    deck) printf 'amdgpu\tamdgpu/vangogh_missing.bin\tUNRESOLVED\n' >> "$1" ;;
  esac
  sleep 1; touch "$1"
}
expect() { # want_rc label cmd...
  want=$1; label=$2; shift 2
  rc=0; "$@" >"$T/out" 2>&1 || rc=$?
  [ "$rc" = "$want" ] || { echo "FAIL: $label (exit $rc, wanted $want)" >&2; cat "$T/out" >&2; exit 1; }
  echo "PASS: $label"
}
run() { GBOS_USB_SOURCE=$U GBOS_DECK_FW_REPORT=$R sh "$M" "$@"; }

U=$T/usb; R=$T/report.tsv
mk_usb "$U" "$T/good.config" "$REL" "$REL"; report "$R"
expect 0 "good Deck build passes --check-only" run --check-only
grep -q "kernel and modules $REL" "$T/out"

expect 2 "a block device is refused as output" run /dev/sdb
grep -q 'only writes an image file' "$T/out"

# Laptop kernel.
U=$T/whl; mk_usb "$U" "$T/good.config" 6.18.21-gbos-whl 6.18.21-gbos-whl; report "$R"
expect 1 "laptop kernel is refused" run --check-only
grep -q 'not a Steam Deck LCD kernel' "$T/out"

# Embedded config that misses a Deck driver.
U=$T/badcfg; mk_usb "$U" "$T/bad.config" "$REL" "$REL"; report "$R"
expect 1 "config without rtw88_8822ce is refused" run --check-only
grep -q 'fails the Deck profile check' "$T/out"

# Modules from another release, and two releases.
U=$T/mism; mk_usb "$U" "$T/good.config" "$REL" 6.18.20-gbos-decklcd; report "$R"
expect 1 "mismatched module release is refused" run --check-only
grep -q 'does not match the kernel release' "$T/out"
U=$T/two; mk_usb "$U" "$T/good.config" "$REL" "$REL"; mkdir -p "$U/modules/lib/modules/6.18.21-gbos-whl"; report "$R"
expect 1 "two module releases are refused" run --check-only

# Kernel replaced after the modules were built (stale gbos-build-id).
U=$T/stale; mk_usb "$U" "$T/good.config" "$REL" "$REL"; echo extra >> "$U/out/BOOTX64.EFI"; report "$R"
expect 1 "stale gbos-build-id is refused" run --check-only
grep -q 'gbos-build-id does not match' "$T/out"

# Firmware report: missing, older than the build, or with unresolved requests.
U=$T/fw; mk_usb "$U" "$T/good.config" "$REL" "$REL"
rm -f "$R"
expect 1 "missing firmware report is refused" run --check-only
report "$R"; touch -d '2000-01-01' "$R"
expect 1 "firmware report older than the build is refused" run --check-only
grep -q 'older than the module build' "$T/out"
report "$R" other
expect 0 "UNRESOLVED firmware for other chips is only a note" run --check-only
grep -q 'navi12_cap.bin' "$T/out"
report "$R" deck
expect 1 "UNRESOLVED Deck GPU firmware is refused" run --check-only
grep -q 'Deck firmware amdgpu/vangogh_missing.bin is UNRESOLVED' "$T/out"
expect 0 "Deck firmware gap is accepted with GBOS_DECK_ALLOW_UNRESOLVED_FW=1" env GBOS_DECK_ALLOW_UNRESOLVED_FW=1 GBOS_USB_SOURCE=$U GBOS_DECK_FW_REPORT=$R sh "$M" --check-only
grep -q WARNING "$T/out"
report "$R"; rm "$U/firmware/rtw88/rtw8822c_fw.bin"
expect 1 "resolved Deck Wi-Fi firmware missing from usb/firmware is refused" run --check-only
grep -q 'rtw8822c_fw.bin is not in' "$T/out"
echo fw > "$U/firmware/rtw88/rtw8822c_fw.bin"
printf 'amdgpu\tamdgpu/vangogh_toc.bin\tamdgpu/vangogh_toc.bin\n' > "$R"; sleep 1; touch "$R"
expect 1 "a report without any Deck Wi-Fi request is refused" run --check-only
grep -q 'no request for rtw88/rtw8822c_' "$T/out"

# Staging: a stub assembler sees the payload make_gbos86_image.sh would get, then writes a fake image.
cat > "$T/assembler.sh" <<'EOF'
#!/bin/sh
set -eu
[ "$GBOS_DECK_USB_TEST_IMAGE" = 1 ]
[ "$1 $2" = "--type standard" ]
S=$GBOS_USB_SOURCE
[ ! -e "$S/install.sh" ] || { echo "install.sh staged" >&2; exit 1; }
[ ! -e "$S/Add-gbOS-to-Windows-BootMenu.bat" ] || { echo "bat staged" >&2; exit 1; }
[ -f "$S/hook.sh" ] && [ -f "$S/out/BOOTX64.EFI" ] && [ -d "$S/firmware/rtw88" ]
grep -qx 'BOOT_FROM=stick' "$S/gbos.cfg"
grep -qx 'MODE=ask' "$S/gbos.cfg"
[ "$(grep -c '^MODE=' "$S/gbos.cfg")" = 1 ]
grep -qx 'DENSITY=200' "$S/gbos.cfg"
echo img > "$3/gbOS86-$(date +%Y%m%d).img"
EOF
report "$R"
expect 0 "image is staged without the installer and with BOOT_FROM=stick" env GBOS_DECK_IMAGE_ASSEMBLER=$T/assembler.sh PATH=/usr/bin:/bin GBOS_USB_SOURCE=$U GBOS_DECK_FW_REPORT=$R sh "$M" "$T/dist"
ls "$T/dist"/gbOS86-decklcd-usbtest-*.img >/dev/null
ls "$T/dist"/gbOS86-decklcd-usbtest-*.img.sha256 >/dev/null
[ -f "$U/install.sh" ] && grep -qx 'MODE=install' "$U/gbos.cfg" && ! grep -q BOOT_FROM "$U/gbos.cfg"
[ -z "$(ls -d "$ROOT"/build/deck-usb.* 2>/dev/null)" ] || { echo "FAIL: staging directory left behind" >&2; exit 1; }
echo "PASS: usb/ unchanged, staging removed"

# The guard in tools/make_gbos86_image.sh, which stops before anything is staged.
G="$ROOT/tools/make_gbos86_image.sh"
expect 1 "make_gbos86_image.sh refuses a Deck kernel on its own" env GBOS_USB_SOURCE=$U sh "$G" --type standard "$T/gdist"
grep -q 'steamdeck/make_usb_test_image.sh' "$T/out"
expect 1 "make_gbos86_image.sh refuses a Deck payload with install.sh" env GBOS_DECK_USB_TEST_IMAGE=1 GBOS_USB_SOURCE=$U sh "$G" --type standard "$T/gdist"
grep -q 'internal-disk installer' "$T/out"
V=$T/clean; cp -R "$U" "$V"; rm -f "$V/install.sh" "$V/Add-gbOS-to-Windows-BootMenu.bat"
printf 'MODE=ask\nBOOT_FROM=stick\n' > "$V/gbos.cfg"
expect 1 "make_gbos86_image.sh refuses a Deck looper image" env GBOS_DECK_USB_TEST_IMAGE=1 GBOS_USB_SOURCE=$V sh "$G" --type looper "$T/gdist"
expect 1 "make_gbos86_image.sh refuses --auto for a Deck image" env GBOS_DECK_USB_TEST_IMAGE=1 GBOS_USB_SOURCE=$V sh "$G" --type standard --auto "$T/gdist"
expect 1 "make_gbos86_image.sh refuses GBOS_CFG_SET of MODE" env GBOS_DECK_USB_TEST_IMAGE=1 GBOS_CFG_SET=MODE=install GBOS_USB_SOURCE=$V sh "$G" --type standard "$T/gdist"
printf 'MODE=ask\n' > "$V/gbos.cfg"
expect 1 "make_gbos86_image.sh refuses a Deck payload without BOOT_FROM=stick" env GBOS_DECK_USB_TEST_IMAGE=1 GBOS_USB_SOURCE=$V sh "$G" --type standard "$T/gdist"
[ ! -e "$T/gdist" ] || [ -z "$(ls -A "$T/gdist")" ] || { echo "FAIL: make_gbos86_image.sh staged files before refusing" >&2; ls -R "$T/gdist" >&2; exit 1; }
# The accepted Deck payload gets past the guard (it then stops later: no Android partitions in this fixture).
printf 'MODE=ask\nBOOT_FROM=stick\n' > "$V/gbos.cfg"
rc=0; env GBOS_DECK_USB_TEST_IMAGE=1 GBOS_USB_SOURCE=$V sh "$G" --type standard "$T/gdist" >"$T/out" 2>&1 || rc=$?
grep -q '== Steam Deck LCD USB test image: no installer, BOOT_FROM=stick' "$T/out" || { echo "FAIL: accepted Deck payload did not pass the guard" >&2; cat "$T/out" >&2; exit 1; }
echo "PASS: accepted Deck payload passes the guard"
# A laptop kernel is not affected by the guard.
W=$T/whl2; mk_usb "$W" "$T/good.config" 6.18.21-gbos-whl 6.18.21-gbos-whl
rc=0; GBOS_USB_SOURCE=$W sh "$G" --type standard "$T/gdist2" >"$T/out" 2>&1 || rc=$?
! grep -q 'Steam Deck' "$T/out" || { echo "FAIL: guard fired on a laptop kernel" >&2; cat "$T/out" >&2; exit 1; }
echo "PASS: laptop kernel untouched by the Deck guard"
echo "all USB test image checks passed"
