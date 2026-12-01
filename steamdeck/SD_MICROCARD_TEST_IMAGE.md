# Steam Deck LCD microSD test image (GBOS86 Android stage0)

This is the architecture-matched image path for the GBOS86 Android payload. It uses the Android-stage0 live volume layout; the ext4/systemd resize and zram services from the generic experiment are not part of this image. It reuses the existing Deck live-USB assembler and wraps its raw GPT output for removable microSD testing. It is distinct from the experimental ext4/systemd image builder.

## Build

```sh
sh steamdeck/make_sd_test_image.sh dist
```

The wrapper first runs a no-image preflight:

```sh
sh steamdeck/sd_image_preflight.sh dist
```

This checks the Deck kernel/module/firmware audit, Android super-image inputs, host tools and free-space estimate; it creates no image.

The script:
- Uses `steamdeck/make_usb_test_image.sh` (Deck kernel/profile, firmware and module checks; excludes the installer).
- Builds the existing standard GPT layout: partition 1 is the EFI FAT32 volume (starts at sector 2048; 256 MiB), partition 2 is the GBOS FAT32 live payload (label GBOS; starts at sector 526336; 6 GiB).
- Runs the read-only post-build verifier (`steamdeck/verify_sd_android_image.sh`) on the final artifact.\n- Verifies the EFI fallback file at `EFI/BOOT/BOOTX64.EFI`.
- Verifies the payload volume contains `gbos/gbos.cfg` with `BOOT_FROM=stick` and `MODE=ask`, has the Android `super.img`, and does not contain the internal installer.
- Writes a dated SD-test image and SHA-256 checksum without overwriting an existing same-date output.

## Boot path

The removable UEFI boot path launches the Deck kernel with its embedded stage0 initramfs. Stage0 is intended to locate the GBOS volume by label and boot live from it. The SD image uses the same volume-label boot flow as the USB live image; SD-card controller initialization and firmware detection must be confirmed on the physical Deck.

## Flash & boot

1. Select the generated `gbOS86-decklcd-sdtest-YYYYMMDD.img` in balenaEtcher.
2. Select the microSD card, verify capacity and device, then flash and safely eject.
3. Shut down the Deck completely; insert the card.
4. Hold Volume Down and press Power to enter Boot Manager.
5. Select the removable EFI/microSD boot entry if offered.
6. Capture boot logs and validate display, input, Wi-Fi/BT, audio, suspend, power and thermals. On the booted GBOS system, run `sh steamdeck/collect_sd_boot_report.sh` (or copy the script to the device) to collect a filtered diagnostic bundle. It excludes userdata and logcat and redacts MAC-like strings; review before sharing.

**This image is not installer-enabled and is intended for live testing only.** It is not yet physically boot-tested on a Deck LCD. Do not install to the SteamOS internal drive. A successful build or static check is not a hardware boot pass.


## Automated self-hosted build

A manual workflow is available at `.github/workflows/steamdeck-sd-image-build.yml`. It requires a configured Linux x86_64 self-hosted Actions runner with Docker, mtools, sgdisk and the other preflight tools. This is intentional: the private/ignored GBOS payload is not present in the Git checkout or hosted CI.

Prepare a persistent payload directory (default `/opt/gbos86-deck-payload`) with. Check or install runner host tools using `sh steamdeck/setup_sd_build_runner.sh --check` or, on a Debian/Ubuntu runner as root, `sudo bash steamdeck/setup_sd_build_runner.sh --install`. This helper does not add users to the Docker group (which is root-equivalent); configure Docker access securely for your runner. Payload directory structure:
- `usb/`: Deck-profile kernel at `out/BOOTX64.EFI`, matching modules, firmware and payload files.
- `super.img` and `super.layout`: built Android dynamic-partition image and layout.
- `build/dl/steamdeck-firmware-report.tsv`: fresh firmware report corresponding to the Deck module build.

Trigger **Steam Deck LCD microSD image build** from Actions, select `port/steamdeck-lcd`, and use the payload directory input. The workflow runs preflight, builds and verifies the image, then uploads the image, checksum and manifest as a 7-day artifact. It requires a self-hosted runner; it is not executed by the regular host-tests workflow.
