# Steam Deck LCD raw microSD release status

**Branch:** `port/steamdeck-lcd`
**Target:** Steam Deck LCD / Jupiter (not OLED)
**Release state:** image-build pipeline prepared; raw image not yet built; physical boot not verified.

## Verified repository facts

- Host-side Steam Deck port CI passes for the recent commits adding service tests, image wrapper/verifier tests, collector tests, workflow checks, and runner setup helper. Confirm the latest CI run before building.
- The architecture-matched raw SD wrapper is `steamdeck/make_sd_test_image.sh`; it reuses the existing Android-stage0 live-image assembler.
- The wrapper's intended image layout is GPT: 256 MiB FAT32 EFI + 6 GiB FAT32 GBOS payload. The GBOS volume is labeled `GBOS`; the payload config forces `BOOT_FROM=stick`, `MODE=ask`, and excludes the internal installer.
- `steamdeck/sd_image_preflight.sh` performs kernel/module/firmware checks, super-image source checks, host-tool checks and disk-space estimation before assembly.
- `steamdeck/verify_sd_android_image.sh` audits the raw image's GPT geometry, EFI fallback, GBOS config, super image and installer exclusion.
- `steamdeck/write_sd_image_manifest.sh` writes SHA256, source commit, kernel release, timestamp, partition geometry, boot mode and hardware-test status.
- `.github/workflows/steamdeck-sd-image-build.yml` is a manual self-hosted build workflow; it uploads the raw image and sidecars as a 7-day artifact.

## Payload gaps observed in the public Git tree

- Deck-profile kernel: **not yet established**. A tracked `usb/out/BOOTX64.EFI` exists, but the Deck-specific build/profile and release string have not been verified in this execution.
- Matching `usb/modules` module tree and build-ID: absent from the public Git tree.
- Fresh Deck module-derived firmware report: absent from the public Git tree.
- Deck firmware payload completeness: not verified against a built Deck module tree.
- Android `super.img` + `super.layout`: absent from the public Git tree.
- Source partition images under `lapis/parts`: absent from the public Git tree.
- Self-hosted runner: not provisioned/available in this session.

The manual build workflow expects a persistent payload directory (default `/opt/gbos86-deck-payload`) containing:
- `usb/` with Deck kernel, modules, firmware and GBOS files
- `super.img` and `super.layout`
- `build/dl/steamdeck-firmware-report.tsv` corresponding to that module build

## Architecture note\n\nThe firstboot ext4 resize and zram units/scripts added during the generic systemd experiment are not used by the GBOS86 Android-stage0 SD image. The Android SD test layout is EFI + FAT32 GBOS payload; it does not have a Linux ext4 root partition. Do not claim those services are installed in or required by the Android image.\n\n## Release gates still open

1. Run `steamdeck/setup_sd_build_runner.sh --check` on the configured runner.
2. Stage the required payload under the configured payload directory.
3. Trigger the manual `Steam Deck LCD microSD image build` workflow.
4. Download the artifact; independently verify checksum and manifest.
5. Flash microSD with Etcher and boot from Deck Boot Manager (Volume Down + Power).
6. Collect `steamdeck/collect_sd_boot_report.sh` diagnostics and complete the physical hardware checklist.

A passing CI test does not establish physical SD bootability. Do not claim a release image or successful boot until the artifact exists and the Deck has actually booted it.
