# Raw microSD image release audit (Steam Deck LCD / Jupiter)

## Current status
This branch has Deck-target detection, kernel configuration checks, firmware request analysis, and a guarded USB live-test image builder. The latest host-side workflow run (commit 83f4cb5f72090c4d3a0ed182bdbd4eea1befe1ae) passed. This is not evidence of a physical Deck boot.

## Release blockers for a standalone raw SD image
- No validated GBOS bootable root filesystem for the Deck is staged.
- No verified Deck kernel/initramfs pair has been boot-tested on the LCD hardware.
- No image packaging pipeline currently builds a GPT + EFI System Partition + rootfs image with UUID/PARTUUID-based root discovery.
- No verified fallback EFI bootloader entry has been demonstrated from a microSD on the Steam Deck firmware.
- No first-boot rootfs expansion/zram configuration is validated for a raw SD image.
- GPU/display orientation, touchscreen, controls, audio, Wi-Fi/BT, fan/TDP and suspend/resume remain physical validation items.

## Minimum safe release gates
1. Build a real Deck-profile kernel and collect its resolved Kconfig, modules, module metadata and firmware report.
2. Produce the actual GBOS userspace/rootfs with boot-critical initramfs tools and drivers; do not substitute a generic rootfs and label it GBOS.
3. Package GPT (ESP FAT32 + root ext4), fallback EFI path, PARTUUID root cmdline/fstab, and first-boot grow service.
4. Run image structural checks (GPT, FAT, EFI file, rootfs, cmdline, fstab, service, kernel/module release matching).
5. Boot microSD on physical LCD Deck; collect serial/journal/dmesg and test display, input, audio, WLAN/BT, sleep/wake, power/thermal.
6. Publish image with SHA256, build provenance and explicit hardware-test report.

## Safety
Image generation should write regular files only. Never automatically write to a block device. Flashing is a separate user-controlled step with device selection.
