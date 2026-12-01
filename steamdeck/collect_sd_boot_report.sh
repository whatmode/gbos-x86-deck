#!/bin/sh
# Read-only diagnostic bundle for a booted GBOS86 Deck LCD SD test image.
# Usage: steamdeck/collect_sd_boot_report.sh [OUTPUT_DIRECTORY]
set -eu
OUTBASE=${1:-/sdcard/Download}
command -v tar >/dev/null 2>&1 || { echo "tar required" >&2; exit 1; }
STAMP=$(date +%Y%m%d-%H%M%S)
WORK=$(mktemp -d)
REPORT="$WORK/report"
mkdir -p "$REPORT"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
{
  echo "GBOS86 Steam Deck LCD microSD diagnostic report"
  echo "Collected: $STAMP"
  echo "Hardware boot tested: report collected from running device"
  echo "Kernel: $(uname -a)"
  echo "Kernel command line:"
  cat /proc/cmdline 2>/dev/null || true
  if command -v getprop >/dev/null 2>&1; then
    echo "Android properties (selected, non-serial):"
    for p in ro.build.version.release ro.build.version.sdk ro.product.model ro.boot.hardware; do
      printf '%s=' "$p"; getprop "$p" 2>/dev/null || true
    done
  fi
} > "$REPORT/summary.txt"
# PCI modalias inventory (IDs only, no device serials or network addresses).
if [ -d /sys/bus/pci/devices ]; then
  for d in /sys/bus/pci/devices/*; do
    [ -d "$d" ] || continue
    printf '%s vendor=%s device=%s class=%s\n' "${d##*/}" "$(cat "$d/vendor" 2>/dev/null)" "$(cat "$d/device" 2>/dev/null)" "$(cat "$d/class" 2>/dev/null)"
  done > "$REPORT/pci-inventory.txt"
fi
cat /proc/bus/input/devices 2>/dev/null > "$REPORT/input-devices.txt" || true
cat /proc/asound/cards 2>/dev/null > "$REPORT/alsa-cards.txt" || true
cat /sys/power/mem_sleep 2>/dev/null > "$REPORT/mem-sleep.txt" || true
ls /sys/class/drm 2>/dev/null > "$REPORT/drm-devices.txt" || true
ls /sys/class/mmc_host 2>/dev/null > "$REPORT/mmc-hosts.txt" || true
cat /proc/partitions 2>/dev/null > "$REPORT/partitions.txt" || true
# Block device names and mount labels are useful for confirming that the microSD was detected.
ls /sys/class/block 2>/dev/null > "$REPORT/block-devices.txt" || true
cat /proc/mounts 2>/dev/null | grep -Ei "mmc|/gbos|vfat|fat" > "$REPORT/relevant-mounts.txt" || true
if command -v findfs >/dev/null 2>&1; then findfs LABEL=GBOS 2>/dev/null > "$REPORT/gbos-volume-device.txt" || true; fi
ls /sys/bus/pci/drivers/sdhci-pci 2>/dev/null > "$REPORT/sdhci-pci-bindings.txt" || true
ls /sys/class/thermal 2>/dev/null > "$REPORT/thermal-zones.txt" || true
lsmod 2>/dev/null > "$REPORT/modules.txt" || true
rfkill list 2>/dev/null > "$REPORT/rfkill.txt" || true
# Filter dmesg to Deck-relevant subsystems and redact MAC addresses.
dmesg 2>/dev/null | grep -Ei 'amdgpu|drm|mmc|sdhci|rtw|firmware|acp|snd|hid|i2c|suspend|resume|thermal|jupiter|steam' | \
  sed -E 's/([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}/<MAC-redacted>/g' > "$REPORT/relevant-dmesg.txt" || true
# Copy selected GBOS stage0 diagnostic text only; never copy Android userdata, logcat, or app data.
for LOGROOT in /gbos/gbos/logs /mnt/gbos/gbos/logs /mnt/GBOS/gbos/logs; do
  [ -d "$LOGROOT" ] || continue
  for BOOTDIR in "$LOGROOT"/boot-*; do
    [ -d "$BOOTDIR" ] || continue
    DEST="$REPORT/stage0-${BOOTDIR##*/}"
    mkdir -p "$DEST"
    for name in kmsg.log hwdetect.txt firmware-report.txt; do
      [ -f "$BOOTDIR/$name" ] || continue
      sed -E 's/([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}/<MAC-redacted>/g' "$BOOTDIR/$name" > "$DEST/$name"
    done
  done
done
mkdir -p "$OUTBASE"
ARCHIVE="$OUTBASE/gbos-deck-sd-report-$STAMP.tar.gz"
tar -czf "$ARCHIVE" -C "$WORK" report
echo "Report created: $ARCHIVE"
echo "Review before sharing; filtered boot logs may still contain device-specific information."
