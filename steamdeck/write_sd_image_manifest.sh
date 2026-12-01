#!/bin/sh
# Write release provenance sidecar for an assembled Deck microSD image.
set -eu
[ "$#" -eq 3 ] || { echo "Usage: $0 IMAGE KERNEL ROOT" >&2; exit 2; }
IMG=$1
KERNEL=$2
ROOT=$3
[ -f "$IMG" ] && [ -f "$KERNEL" ] || { echo "manifest inputs missing" >&2; exit 1; }
KREL=$(grep -a -m1 -o '[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*-gbos-decklcd (' "$KERNEL" | sed 's/ ($//' || echo unknown)
COMMIT=$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)
SHA=$(sha256sum "$IMG" | awk '{print $1}')
MANIFEST="$IMG.manifest.txt"
cat > "$MANIFEST" <<EOF
Image: $(basename "$IMG")
SHA256: $SHA
Source commit: $COMMIT
Deck kernel release: $KREL
Build timestamp UTC: $(date -u +%Y-%m-%dT%H:%M:%SZ)
GPT: 2 partitions
ESP: sector 2048, 524288 sectors, FAT32 label EFI
GBOS payload: sector 526336, FAT32 label GBOS
Boot config: BOOT_FROM=stick, MODE=ask
Internal installer: excluded
Hardware boot-tested: NO
EOF
echo "Manifest: $MANIFEST"
