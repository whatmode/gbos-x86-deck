# Steam Deck LCD port (gbOS86)

**Target:** original Steam Deck LCD (Valve codename Jupiter; not OLED/Galileo).

This is a hardware-port workstream, not a claim of working Android support. The first milestones are
hardware identification, a diagnostic inventory, and a kernel/module audit. Do not install to the
Deck's internal storage during early testing; use a USB boot test image and preserve SteamOS recovery.

## Current port status

- [x] Dedicated branch: `port/steamdeck-lcd`
- [x] LCD-only target scope and conservative DMI matching
- [x] Integrated LCD DMI recognition in the main host hardware detector (model label only)
- [x] Integration regression test for Jupiter/LCD vs Galileo/OLED
- [x] Read-only diagnostic inventory script
- [ ] Verify DMI strings and PCI/USB inventory on physical LCD Deck
- [ ] Kernel configuration and module/firmware coverage audit
- [ ] Boot test with logs, display, input, audio, wireless
- [ ] GPU/Vulkan, touchscreen, controller, suspend/resume validation
- [ ] Deck-targeted image builder and install/update safeguards

## Identification

The detection helper checks DMI vendor/product fields and accepts known Steam Deck/Jupiter strings.
It intentionally does not match OLED identifiers. Detection is not enough to enable device-specific
changes; each feature needs its own verified device evidence.

## Detection tests

From the repository root, run the helper and integration tests:

```sh
sh steamdeck/tests/test_detect.sh
sh steamdeck/tests/test_integrated_detect.sh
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
