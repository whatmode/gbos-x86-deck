#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
BUILD="$ROOT/kernel/build_kernel.sh"
# Deck support must be opt-in and guarded in the container-side build script.
grep -Fq 'GBOS_STEAMDECK_LCD="${GBOS_STEAMDECK_LCD:-0}"' "$BUILD"
grep -Fq 'if [ "${GBOS_STEAMDECK_LCD:-0}" = 1 ]; then' "$BUILD"
grep -Fq 'configure_steamdeck.py --check /build/out/.config' "$BUILD"
grep -Fq 'configure_steamdeck.py /build/out/.config /build/out/.config.deck' "$BUILD"
echo "PASS: Deck kernel profile is opt-in and resolved-config checked"
