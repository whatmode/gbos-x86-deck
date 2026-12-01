# GBOS86 Steam Deck LCD microSD — Hardware Acceptance Runbook

**Target:** original Steam Deck LCD (Jupiter/Aerith), not OLED.
**Test image:** `gbOS86-decklcd-sdtest-YYYYMMDD.img`
**Current status:** untested on physical hardware.

## Safety and preparation

- Use a microSD card dedicated to testing. Flash the raw image with balenaEtcher.
- Verify card identity and capacity before flashing.
- Do not select any GBOS installer or internal-disk installation mode. The image must be live-only and omit `gbos/install.sh`.
- Preserve SteamOS recovery media.
- Keep the test device on AC power during first boot and hardware tests.

## Boot

1. Fully shut down the Deck.
2. Insert the microSD.
3. Hold Volume Down and press Power to open Boot Manager.
4. Select the removable EFI/microSD boot entry if listed.
5. Record whether firmware detects the card and whether the EFI fallback starts.
6. Record boot stage reached: UEFI / stage0 / Android init / GBOS UI.

## Evidence collection

On the running GBOS system, run the diagnostic collector (copy it to the device if it is not present):

```sh
sh steamdeck/collect_sd_boot_report.sh
```

Review the report before sharing. It contains system/kernel diagnostics and hardware identifiers; it deliberately excludes userdata and logcat.

## Acceptance checks

| Test | Evidence / method | Pass criterion |
|---|---|---|
| UEFI removable boot | Boot Manager observation | SD/EFI entry visible and selected |
| EFI fallback | Image verifier and boot result | `EFI/BOOT/BOOTX64.EFI` exists and starts |
| SD controller | Report `pci-inventory.txt`, `sdhci-pci-bindings.txt`, `block-devices.txt` | SD reader enumerated and controller driver bound |
| GBOS volume | `gbos-volume-device.txt`, relevant mounts, stage0 logs | Label GBOS found and payload volume mounted |
| Android boot | Stage0 boot logs / UI | Android init and GBOS UI reached |
| Display | `drm-devices.txt`, display observation | Correct orientation, 800x1280 native panel, no persistent corruption |
| Touchscreen | Touch events / interaction | Touch input maps correctly |
| Steam controls | Input inventory and interactive test | Buttons, sticks, triggers and trackpads operate |
| GPU | Relevant dmesg + actual UI responsiveness | AMDGPU initializes without fatal errors; usable acceleration/UI |
| Audio | `alsa-cards.txt`, speaker/mic interactive test | Speaker, headphone and microphone paths work as expected |
| Wi-Fi | RFKill + Android Wi-Fi settings | Scan, association and data connectivity work |
| Bluetooth | Android Bluetooth settings | Pairing and reconnect work |
| Suspend/resume | `mem-sleep.txt`, sleep/wake cycle | Deck wakes without display/input/storage failure |
| Thermals/fan | thermal inventory and monitoring | No abnormal thermal shutdown, fan control operational |
| SD persistence | Reboot after test, image volume | Card remains readable and boot config unchanged |
| Internal disk safety | Image contents and boot flow | Installer absent; SteamOS internal disk untouched |

## Failure triage

- **UEFI sees no card:** verify image partition table/ESP, card seating and firmware entry.
- **EFI starts but stage0 cannot find GBOS:** capture stage0 logs; inspect SD controller/module binding and the GBOS volume label.
- **Android init fails:** capture filtered kernel logs, module/firmware report and stage0 logs; do not attempt an internal-disk install.
- **UI boots but display is rotated/black:** record DRM inventory, relevant dmesg and panel behavior.
- **Input/audio/WLAN/suspend failures:** capture report, test one subsystem at a time and retain the image checksum for reproducibility.

## Release criteria

A release requires:
1. Build preflight passes.
2. Image assembly completes.
3. Read-only image verifier passes.
4. Checksum and provenance manifest are published.
5. Physical microSD boot reaches GBOS.
6. All critical checks (display, input, SD storage, audio, WLAN, suspend/resume, internal-drive safety) pass or are explicitly documented as known limitations.
7. Diagnostic report is attached to the release/test record.

CI passing is not a substitute for the physical test. Never change the manifest's hardware-tested status without evidence from the actual Steam Deck LCD.
