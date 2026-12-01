# Experimental generic systemd-rootfs image builder — NOT GBOS86 Android

The experimental builder creates a raw file with GPT, a 512 MiB FAT32 ESP, and an ext4 systemd root partition. It is a generic Linux experiment, not a GBOS86 Android image. Use the Android stage0 image path in `steamdeck/SD_MICROCARD_TEST_IMAGE.md` for the intended GBOS microSD test. It does not flash a disk or write to a block-device output. The script refuses output paths under /dev, block devices, and pre-existing files.

## Build-host packages (Debian/Ubuntu)

```sh
sudo apt-get update
sudo apt-get install -y parted gdisk util-linux dosfstools e2fsprogs rsync grub-efi-amd64-bin grub-efi-amd64
```

## Inputs

- `ROOTFS_DIR`: complete x86_64 GBOS root filesystem; systemd required.
- `BOOT_FILES_DIR/vmlinuz`: real Deck-profile kernel.
- `BOOT_FILES_DIR/initrd.img`: matching initramfs with SD/MMC controller, block, partition and ext4 support.
- Rootfs must include `growpart`, `resize2fs`, `zramctl`, `swapon`, `modprobe` and kernel modules/firmware needed by its services.
- Kernel and initramfs must be a matching pair. This script does not validate their internal module ABI or hardware boot.

## Build

```sh
GBOS_SD_SYSTEMD_EXPERIMENT=1 bash steamdeck/build_sd_image.sh ROOTFS_DIR BOOT_FILES_DIR dist/generic-systemd-deck.img 8192
```

The script requires sudo for loop devices, formatting and mounts. It creates a file only, never writes to a selected physical disk. It refuses an existing output file; intentionally remove/rename the old artifact first. An explicit `GBOS_SD_SYSTEMD_EXPERIMENT=1` opt-in is mandatory so this experimental Android-incompatible builder is not mistaken for the GBOS release path. After a successful build it writes `IMAGE.sha256`. Run the read-only structural verifier after packaging:

```sh
sh steamdeck/verify_sd_image.sh dist/gbos-deck-lcd.img
```

The verifier attaches a read-only loop device and mounts both partitions read-only. It checks GPT integrity, partition types, the EFI fallback executable and PE/EFI type, GRUB root PARTUUID, generated fstab root and ESP PARTUUIDs, first-boot scripts/units and enabled symlinks. It prints the image checksum. It does not boot the image or certify Deck hardware compatibility.

The ESP contains `vmlinuz`, `initrd.img`, GRUB configuration and the removable fallback `EFI/BOOT/BOOTX64.EFI`. GRUB loads from the ESP using its FAT UUID; Linux root discovery uses `root=PARTUUID=...` and `rootwait`. The image rootfs fstab is generated with actual partition UUIDs.

First-boot resize and zram units/scripts are installed and enabled in the rootfs. Service packages and systemd must be present in the rootfs.

## Limitations / release gates

- This is an image packaging implementation, not proof the supplied GBOS payload boots.
- The Deck-specific initramfs must be built to match the kernel and include SD root support.
- Kernel firmware, modules and userspace hardware compatibility are not automatically proven by the builder.
- A successful image build explicitly labels the image as not hardware boot-tested.
- Verify GPT, ESP contents, fstab, PARTUUID and checksum; boot on physical LCD Deck before calling the image a release.
- The current CI job performs static/syntax tests only; it does not run privileged image construction.
