#!/bin/bash
# Set up or check a Linux self-hosted runner for Deck LCD SD image builds.
# Usage: steamdeck/setup_sd_build_runner.sh [--check|--install] [PAYLOAD_DIR]
set -euo pipefail
MODE=check
PAYLOAD=/opt/gbos86-deck-payload
if [ "$#" -gt 0 ]; then
  case "$1" in --check) MODE=check ;; --install) MODE=install ;; *) PAYLOAD=$1 ;; esac
  shift
fi
if [ "$#" -gt 0 ]; then PAYLOAD=$1; fi
PACKAGES="docker.io mtools gdisk dosfstools parted coreutils util-linux rsync git file"
if [ "$MODE" = install ]; then
  [ "$(id -u)" = 0 ] || { echo "--install must run as root (sudo)" >&2; exit 1; }
  command -v apt-get >/dev/null 2>&1 || { echo "installer supports Debian/Ubuntu apt hosts only" >&2; exit 1; }
  apt-get update
  apt-get install -y $PACKAGES
  if command -v systemctl >/dev/null 2>&1; then systemctl enable --now docker; fi
fi
FAIL=0
for cmd in docker mdir mtype sgdisk mkfs.vfat parted rsync git file; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "MISSING host command: $cmd"; FAIL=1; }
done
if command -v docker >/dev/null 2>&1; then
  docker info >/dev/null 2>&1 || { echo "Docker daemon unavailable or runner user lacks permission"; FAIL=1; }
fi
if [ -d "$PAYLOAD" ]; then
  echo "Payload directory exists: $PAYLOAD"
else
  echo "Payload directory missing: $PAYLOAD"
  if [ "$MODE" = install ]; then mkdir -p "$PAYLOAD"; fi
fi
if [ "$FAIL" = 0 ]; then
  echo "PASS: host tools and Docker access are ready"
else
  echo "FAIL: runner prerequisites are incomplete" >&2
  echo "Do not add the runner user to the docker group without understanding that it grants root-equivalent access." >&2
  exit 1
fi
echo "Payload must contain usb/, super.img, super.layout, and build/dl/steamdeck-firmware-report.tsv"
