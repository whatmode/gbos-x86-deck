#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
BUILD="$ROOT/kernel/build_kernel.sh"
# Deck support must be opt-in and guarded in the container-side build script.
grep -Fq 'GBOS_STEAMDECK_LCD="${GBOS_STEAMDECK_LCD:-0}"' "$BUILD"
grep -Fq 'if [ "${GBOS_STEAMDECK_LCD:-0}" = 1 ]; then' "$BUILD"
grep -Fq 'configure_steamdeck.py --check /build/out/.config' "$BUILD"
# Keep the default toolchain directory consistent with fetch_kernel_sources.sh.
grep -Fq 'C=${CLANG_DIR:-/build/inputs/clang-r584948b}' "$BUILD"
grep -Fq 'CLANG_DIR=clang-r584948b' "$ROOT/kernel/fetch_kernel_sources.sh"
# Deck firmware is resolved only after the new module tree has been copied to usb/modules.
grep -Fq 'sh "$ROOT/steamdeck/refresh_firmware.sh" "$ROOT/build/dl"' "$BUILD"
grep -Fq 'fw_wanted.py $REPO/usb/modules' "$ROOT/tools/fetch_firmware.sh"
# The refresh comes after the module tree is copied, depmod-checked and build-ID stamped (the docker heredoc ends first).
copy_line=$(grep -n 'cp -a /build/modroot_all/lib/modules /host/usb/modules/lib/' "$BUILD" | cut -d: -f1)
id_line=$(grep -n 'module_build_id.sh' "$BUILD" | head -1 | cut -d: -f1)
fw_line=$(grep -n 'steamdeck/refresh_firmware.sh' "$BUILD" | tail -1 | cut -d: -f1)
[ "$copy_line" -lt "$fw_line" ] && [ "$id_line" -lt "$fw_line" ] || { echo "FAIL: Deck firmware refresh runs before the module tree is in place" >&2; exit 1; }
# fw_wanted.py runs outside a pipeline in fetch_firmware.sh, so set -e sees its failure.
grep -Fq 'FW_WANTED_FLAGS > $W/modules-want.txt' "$ROOT/tools/fetch_firmware.sh"
grep -Fq 'configure_steamdeck.py /build/out/.config /build/out/.config.deck' "$BUILD"
# The AMDI0010 PSP arbitration quirk must remain Deck-only and fail closed if context drifts.
grep -Fq 'DECK_I2C_PATCH=/host/steamdeck/patches/0001-i2c-designware-amdi0010-psp-arbitration.patch' "$BUILD"
# The container script is an unquoted heredoc: an unescaped $DECK_I2C_PATCH is expanded by the host shell, where it is
# unset, so the container ran `git apply --check ""` and every Deck build stopped there. The reference must be escaped.
grep -Fq 'git -C /build/src apply --check "\$DECK_I2C_PATCH"' "$BUILD"
grep -Fq 'git -C /build/src apply "\$DECK_I2C_PATCH"' "$BUILD"
# Render the first container heredoc the way the host shell does and check what the container would actually run.
RENDER=$(mktemp -d)
awk '/bash -s <<EOF/{n++; if(n==1){f=1; next}} f&&/^EOF$/{exit} f' "$BUILD" > "$RENDER/tmpl"
# build_kernel.sh runs under /bin/sh; bash is used here only to render the heredoc text (same POSIX expansion rules).
env -u DECK_I2C_PATCH C=/build/inputs/clang-r584948b JOBS=8 GBOS_STEAMDECK_LCD=1 W=/tmp bash -c 't=$(cat "$1"); eval "cat <<EOF
$t
EOF"' _ "$RENDER/tmpl" > "$RENDER/container.sh"
grep -Fq 'git -C /build/src apply --check "$DECK_I2C_PATCH"' "$RENDER/container.sh" \
  || { echo "FAIL: rendered container script does not keep \$DECK_I2C_PATCH for the container" >&2; exit 1; }
! grep -Fq 'apply --check ""' "$RENDER/container.sh" || { echo "FAIL: Deck patch path expands to empty on the host" >&2; exit 1; }
bash -n "$RENDER/container.sh"
rm -rf "$RENDER"
grep -Fq 'ACCESS_INTR_MASK | ARBITRATION_SEMAPHORE' "$ROOT/steamdeck/patches/0001-i2c-designware-amdi0010-psp-arbitration.patch"
# Exercise the patch itself against the exact upstream ACPI match-table context.
TMP_PATCH=$(mktemp -d)
trap 'rm -rf "$TMP_PATCH"' EXIT HUP INT TERM
mkdir -p "$TMP_PATCH/drivers/i2c/busses"
i=0
while [ "$i" -lt 344 ]; do echo "/* fixture */" >> "$TMP_PATCH/drivers/i2c/busses/i2c-designware-platdrv.c"; i=$((i+1)); done
cat >> "$TMP_PATCH/drivers/i2c/busses/i2c-designware-platdrv.c" <<'EOF'
	{ "AMD0010", ACCESS_INTR_MASK },
	{ "AMDI0010", ACCESS_INTR_MASK },
	{ "AMDI0019", ACCESS_INTR_MASK | ARBITRATION_SEMAPHORE },
	{ "AMDI0510", 0 },
EOF
git -C "$TMP_PATCH" apply --check "$ROOT/steamdeck/patches/0001-i2c-designware-amdi0010-psp-arbitration.patch"
git -C "$TMP_PATCH" apply "$ROOT/steamdeck/patches/0001-i2c-designware-amdi0010-psp-arbitration.patch"
grep -Fq '{ "AMDI0010", ACCESS_INTR_MASK | ARBITRATION_SEMAPHORE }' "$TMP_PATCH/drivers/i2c/busses/i2c-designware-platdrv.c"
grep -Fq 'if [ "${GBOS_STEAMDECK_LCD:-0}" = 1 ]; then' "$BUILD"
echo "PASS: Deck kernel profile is opt-in and resolved-config checked"
