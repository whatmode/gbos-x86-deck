# Steam Deck LCD port (gbOS86)

**Target:** original Steam Deck LCD (Valve codename Jupiter; not OLED/Galileo).

This is a hardware-port workstream, not a claim of working Android support. The first milestones are
hardware identification, a diagnostic inventory, and a kernel/module audit. Do not install to the
Deck's internal storage during early testing; use a USB boot test image and preserve SteamOS recovery.

## Current port status

- [x] Dedicated branch: `port/steamdeck-lcd`
- [x] LCD-only target scope and conservative DMI matching
- [x] Integrated LCD DMI recognition in the main host hardware detector (model label only)
- [x] Read-only diagnostic inventory script
- [x] Kernel config overlay tool and post-`olddefconfig` symbol checker
- [x] Explicit opt-in integration in `kernel/build_kernel.sh` (`GBOS_STEAMDECK_LCD=1`); generic builds remain unchanged
- [x] Integration regression test for Jupiter/LCD vs Galileo/OLED
- [ ] Verify DMI strings and PCI/USB inventory on physical LCD Deck
- [ ] Resolve kernel symbols with the exact Google kernel source and build/test modules
- [ ] Verify/backport AMDI0010 PSP arbitration only if the Deck controller requires it
- [x] Wire Deck firmware refresh to the completed module build (firmware requests are derived from actual `.ko` metadata)
- [ ] Run the firmware refresh on a real Deck kernel build and review unresolved requests
- [ ] Validate Android userspace display/audio/input compatibility
- [ ] Boot test with logs, display, input, audio, wireless
- [ ] GPU/Vulkan, touchscreen, controller, suspend/resume validation
- [x] Deck USB live test image builder (live only, no installer) and guard in `tools/make_gbos86_image.sh`
- [x] Architecture-matched raw microSD wrapper (`steamdeck/make_sd_test_image.sh`) with GPT/EFI/GBOS volume checks\n- [x] Preflight, read-only Android image verifier, checksum/provenance manifest\n- [x] Manual self-hosted Actions image build workflow and runner setup helper\n- [x] Read-only boot report collector (PCI, SD block/mount, display, audio, input, RFKill)
- [ ] Run the image builder with actual Deck kernel + GBOS payload and inspect `.img`
- [ ] Boot microSD image on physical LCD Deck and validate hardware

## Release tracking\n\nSee [`SD_RELEASE_STATUS.md`](SD_RELEASE_STATUS.md) for current payload gaps, CI evidence and release gates.\nThe physical test procedure is in [`SD_HARDWARE_ACCEPTANCE.md`](SD_HARDWARE_ACCEPTANCE.md).\n\n## Known LCD hardware targets

The following IDs are reference targets from Linux hardware documentation, not observations from this user's Deck:
- GPU: AMD Van Gogh / custom RDNA 2, PCI `1002:163f`
- LCD Wi-Fi: Realtek RTL8822CE, PCI `10ec:c822`
- LCD Bluetooth: USB `13d3:3553`
- Audio coprocessor: AMD ACP, PCI `1022:15e2`
- Touchscreen: FocalTech, I2C-HID `2808:1015`
- Steam Deck controls: USB HID `28de:1205`
- microSD reader: PCI `1217:8621`

For the RTL8822CE Wi-Fi device, linux-firmware documents `rtw88/rtw8822c_fw.bin` as the normal firmware and `rtw88/rtw8822c_wow_fw.bin` for wake-on-wireless. The latter is only needed if wake-on-wireless is required, but should be included if the kernel module requests it. The build's `tools/fw_wanted.py` audit must be run against the actual compiled Deck module tree before packaging; do not hand-maintain a guessed firmware list. The Bluetooth USB function needs its own `btusb`/`btrtl` support and firmware. Do not assume a driver module alone is sufficient.

These IDs are useful for auditing modalias coverage, but a matching ID does not prove that the driver, firmware,
Android input mapping, or HAL integration works in gbOS86. The LCD Wi-Fi driver path is expected to be rtw88/8822ce;
Bluetooth is a separate USB function. Do not substitute OLED/Galileo's Qualcomm network IDs.

## Kernel overlay

`kernel/configure_steamdeck.py BASE.config OUT.config` applies a first-pass config overlay.
For the integrated build, set `GBOS_STEAMDECK_LCD=1` when invoking `kernel/build_kernel.sh`; it runs `olddefconfig` and the symbol checker automatically. For manual use, run `make olddefconfig` in the exact kernel source tree, followed by `python3 kernel/configure_steamdeck.py --check /path/to/resolved/.config`. The checker fails if any requested symbol is absent or resolves to a different value. The overlay now includes the Van Gogh ACP5x/Vangogh ASoC audio path and its SPI master dependency (the Jupiter machine driver selects the NAU8821 and CS35L41 codec drivers), AMD PMC, DesignWare core/platform I2C support, and the AMD PSP semaphore support symbols (`CRYPTO_DEV_CCP_DD`, `CRYPTO_DEV_SP_PSP`, `I2C_DESIGNWARE_AMDPSP`) alongside Steam controller force feedback. Important limitation: enabling those Kconfig symbols only compiles the semaphore support; the upstream DesignWare ACPI table currently marks `AMDI0010` with `ACCESS_INTR_MASK` alone, while the PSP arbitration flag is set for `AMDI0019`. The pinned Android kernel does not include that flag for `AMDI0010`. The Deck-only build now applies `steamdeck/patches/0001-i2c-designware-amdi0010-psp-arbitration.patch`, guarded by `GBOS_STEAMDECK_LCD=1` and checked with `git apply --check`; generic laptop builds are unchanged. This enables the existing PSP arbitration code path at the ACPI match layer, but successful PSP mailbox access and touchscreen operation still require a real Deck boot test. This is not yet proof of touchscreen operation. The helper test is `sh steamdeck/tests/test_configure.sh`.
For Deck builds, `kernel/build_kernel.sh` runs `steamdeck/refresh_firmware.sh build/dl` after it has copied the newly built module tree into `usb/modules`, checked its `modules.dep` and stamped its build ID. The refresh first checks, before downloading anything, that `usb/modules/lib/modules` holds exactly one release, that it is a `-gbos-decklcd` release, that it has `modules.dep`, and that the Deck driver modules are present (`amdgpu`, `rtw88_8822c`, `rtw88_8822ce`, `btusb`, `btrtl`, `hid_steam`, `i2c_hid_acpi`, `snd_pci_acp5x`, `snd_soc_acp5x_mach`); any failure stops the Deck build. It then runs `tools/fetch_firmware.sh` with `GBOS_FW_REQUIRE_MODULES=1`, which uses `tools/fw_wanted.py` to derive firmware requests from the actual module binaries (plain `.ko`, `.ko.xz`/`.ko.gz`/`.ko.zst`, and `modules.builtin.modinfo` for drivers built into the kernel) and merges the matching linux-firmware and SOF payloads into `usb/firmware`. `fw_wanted.py` now runs outside the shell pipeline, so a failure in it stops the script instead of silently producing an empty list. Afterwards the refresh writes `build/dl/steamdeck-firmware-report.tsv`: every firmware name the Deck driver modules request, with the linux-firmware path that satisfies it or `UNRESOLVED`. Unresolved names are reported, never replaced with guessed filenames. Upstream v6.18 `rtw8822c.c` requests `rtw88/rtw8822c_fw.bin` and `rtw88/rtw8822c_wow_fw.bin`; whether the pinned kernel's module asks for the same names is only known once the report is generated from a real build.

To redo only the firmware step without rebuilding the kernel, run `sh steamdeck/refresh_firmware.sh` (it reuses the linux-firmware clone in `build/dl`). `sh steamdeck/refresh_firmware.sh --plan` checks the module tree and lists what the Deck driver modules request, without downloading anything. Neither has been run against a compiled Deck module tree yet, so the resulting payload and report remain unverified. The first fetch can be large because the firmware source is a shallow linux-firmware clone and SOF bundle download. `tools/deploy_stick.sh` also detects the `-gbos-decklcd` module release and syncs changed firmware files for that profile; it includes those differences in its published-update-set protection check. Firmware deployment is therefore covered by a host fixture test, but no real Deck firmware payload has been generated yet.

`build.sh` (the laptop image) only knows the `-gbos-whl` kernel release. With a Deck build in `usb/` it used to treat the module tree as missing, delete `usb/modules` and unpack the laptop release tarball over it. It now runs `steamdeck/guard_laptop_build.sh` first and stops, changing nothing, when `usb/out/BOOTX64.EFI` or `usb/modules` is a `-gbos-decklcd` build. `tools/install_dualboot.sh` writes disks and stays `-gbos-whl` only; it is not changed and must not be used for the Deck.

## USB test image

`sh steamdeck/make_usb_test_image.sh [OUT_DIR]` turns a Deck kernel build in `usb/` into an image file (`gbOS86-decklcd-usbtest-DATE.img` plus `.sha256`, in `dist/` by default). It only writes a file: it refuses a `/dev/...` output, never opens a block device, and writing the file to a USB stick is the user's step. `--check-only` runs the checks without building. Before anything is staged it requires a `-gbos-decklcd` `usb/out/BOOTX64.EFI` whose embedded config passes `configure_steamdeck.py --check`, exactly one matching module release with `modules.dep` and a `gbos-build-id` that matches the kernel and modules, and a firmware report from `steamdeck/refresh_firmware.sh` that is newer than the module build, in which every `amdgpu/vangogh_*` and `rtw88/rtw8822c_*` request is resolved and present in `usb/firmware` (`GBOS_DECK_ALLOW_UNRESOLVED_FW=1` accepts a gap with a warning). Other `UNRESOLVED` names, for chips the same drivers also serve, are listed as notes.

The image is a live test stick, not an installer. The script stages a copy of `usb/` without `install.sh` (the internal-disk installer/updater) and without the Windows boot-menu helper, and writes `MODE=ask` plus `BOOT_FROM=stick` into that copy's `gbos.cfg`. With `BOOT_FROM=stick`, `stage0_init.sh` always takes choice 1 (live from the stick) and never shows the menu; were `MODE=install` ever reached, stage0 stops with `MODE=install but gbos/install.sh is missing`. `usb/` itself is not changed. The image is then assembled by `tools/make_gbos86_image.sh --type standard`, which needs Docker and the Android partitions like any standard image.

`tools/make_gbos86_image.sh` now recognises a `-gbos-decklcd` kernel and refuses it unless it is called from the Deck script (`GBOS_DECK_USB_TEST_IMAGE=1`) with a payload that has no `install.sh` or Windows helper, `MODE=ask` and `BOOT_FROM=stick`; it also refuses the looper layout, `--auto` host tailoring, `GBOS_CFG_SET` of `MODE` or `BOOT_FROM`, and the IPU6 camera bridge for Deck kernels. Laptop kernels are unaffected. The test is `sh steamdeck/tests/test_usb_test_image.sh` (fixture kernels and module trees; no real image is assembled there). No Deck image has been booted.

Kconfig dependencies: `kernel/configure_steamdeck.py --check` now also requires the symbols the requested drivers select to resolve to `m` or `y` after `olddefconfig`: `SND_SOC`, `SND_AMD_ACP_CONFIG`, `SND_SOC_NAU8821` (headset codec), `SND_SOC_CS35L41_SPI` and `SND_SOC_MAX98388` (amps selected by the Van Gogh machine driver), `RTW88_CORE`, `RTW88_8822C`, `I2C_HID_CORE` and `INPUT_FF_MEMLESS`. The overlay now also requests `CRYPTO_DEV_CCP=y` (the menu that contains `CRYPTO_DEV_CCP_DD` and `CRYPTO_DEV_SP_PSP`) and `BT_HCIBTUSB_RTL=y` (the only selector of the prompt-less `BT_RTL`). These come from reading upstream v6.18 Kconfig files, not the pinned kernel tree, and no kernel has been configured or built with them.

The overlay is wired into the kernel build only when `GBOS_STEAMDECK_LCD=1` is explicitly set. It is applied after the generic laptop profile, receives a distinct `-gbos-decklcd` kernel release suffix, and is checked after both `olddefconfig` passes. The check proves only that Kconfig retained the requested values; it does not prove that the drivers compile, bind, have firmware, or work with Android userspace. Do not flash or install the resulting image on internal storage before USB boot and recovery testing.

## Detection tests

From the repository root, run:

```sh
sh steamdeck/tests/test_detect.sh
sh steamdeck/tests/test_integrated_detect.sh
sh steamdeck/tests/test_configure.sh
sh steamdeck/tests/test_build_profile.sh
```

The integrated detector labels the LCD Deck but deliberately does not alter graphics, boot, or install settings yet.

## Diagnostics

Run `steamdeck/collect.sh` on the Deck from a Linux environment. It only reads system information
and writes a report to stdout; it does not modify files, load drivers, or install anything. Review
the report before sharing because it includes device IDs and system details.

## Port principles

1. Preserve existing generic laptop paths.
2. Keep LCD and OLED support separate until verified.
3. Don't change bootloader, partitioning, or internal-storage contents for diagnostics.
4. Treat missing modules/firmware and Android HAL compatibility as separate blockers.
5. Hardware test results must be labeled as tested on physical hardware or simulated/host-only.

## First pinned build

`steamdeck/reports/` records the first host build of the Deck kernel from the pinned inputs: the resolved config, the real firmware report and the input pins and checksums (`steamdeck/reports/README.md`). `sh steamdeck/tests/test_pinned_build_record.sh` keeps the profile check and the firmware gate consistent with that record. It was a host build and a QEMU start only; nothing was run on a Deck.
