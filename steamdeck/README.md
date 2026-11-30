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
- [ ] Deck-targeted image builder and install/update safeguards

## Known LCD hardware targets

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
For Deck builds, `kernel/build_kernel.sh` now runs `tools/fetch_firmware.sh` after copying the newly built module tree into `usb/modules`. That script uses `tools/fw_wanted.py` to derive firmware requests from the actual module binaries, then merges the matching linux-firmware and SOF payloads into `usb/firmware`; this is intended to pick up Van Gogh `amdgpu`, RTL8822CE `rtw88`, and RTL Bluetooth requests without guessing filenames. The firmware fetch has not yet been executed against a compiled Deck module tree, so the resulting payload and unresolved-request report remain unverified. The first fetch can be large because the firmware source is a shallow linux-firmware clone and SOF bundle download. `tools/deploy_stick.sh` also detects the `-gbos-decklcd` module release and syncs changed firmware files for that profile; it includes those differences in its published-update-set protection check. Firmware deployment is therefore covered by a host fixture test, but no real Deck firmware payload has been generated yet.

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
