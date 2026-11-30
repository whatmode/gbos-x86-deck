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
grep -Fq 'configure_steamdeck.py /build/out/.config /build/out/.config.deck' "$BUILD"
# The AMDI0010 PSP arbitration quirk must remain Deck-only and fail closed if context drifts.
grep -Fq 'DECK_I2C_PATCH=/host/steamdeck/patches/0001-i2c-designware-amdi0010-psp-arbitration.patch' "$BUILD"
grep -Fq 'git -C /build/src apply --check "$DECK_I2C_PATCH"' "$BUILD"
grep -Fq 'git -C /build/src apply "$DECK_I2C_PATCH"' "$BUILD"
grep -Fq 'ACCESS_INTR_MASK | ARBITRATION_SEMAPHORE' "$ROOT/steamdeck/patches/0001-i2c-designware-amdi0010-psp-arbitration.patch"
grep -Fq 'if [ "${GBOS_STEAMDECK_LCD:-0}" = 1 ]; then' "$BUILD"
echo "PASS: Deck kernel profile is opt-in and resolved-config checked"
