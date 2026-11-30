# First pinned Steam Deck LCD kernel build (host only)

Recorded 2026-11-30. This is a record of one host build and what was read back from it. Nothing here was run on a Steam Deck: no boot, no hardware test, no firmware load.

## Inputs

| Input | Pin | Check |
|---|---|---|
| Kernel source | AOSP kernel/common `3938c8d97142d5cf31543aa96f864a2cf832dda0` (android17-6.18, `KSRC_COMMIT` in `kernel/fetch_kernel_sources.sh`) | release `6.18.21-gbos-decklcd` |
| Compiler | AOSP prebuilts/clang/host/linux-x86 `29182889399818f97baa65ea238c80e8117981eb` (tag android-17.0.0_r1), `clang-r584948b` | `bin/clang-22` sha256 `42e1da2db17e6d44d86b491c27cc1a84419caac8e886ef9f0d6578406085ebdc`, clang 22.0.1 (llvm-project `2d65e4108033`) |
| KernelSU | tiann/KernelSU `v3.3.1` = `0c0fdb960178fa12d80d6cbcfdcb6ad8be6a865d` | `CONFIG_KSU=y` |
| Base config | the `IKCONFIG` of the shipped laptop kernel in `usb/out/BOOTX64.EFI`, as `kernel/build_kernel.sh` uses it | |
| Deck fragment | `kernel/configure_steamdeck.py` at this commit | `--check`: all 55 requests and 9 selected dependencies resolved |
| Deck patch | `steamdeck/patches/0001-i2c-designware-amdi0010-psp-arbitration.patch` | applied cleanly; `AMDI0010` carries `ARBITRATION_SEMAPHORE` in the built tree |
| Stage0 busybox | Debian trixie `busybox-static_1.37.0-6+b9_amd64.deb` (the package `tools/fetch_busybox.sh` installs) | .deb sha256 `598a3fd92bdafc34cd81196b2952ad36e910e47a4ecf162f8ce5e8e262598e53`, checked against the trixie Packages index |
| linux-firmware | `3c804b10fbda6f0f103cc9007cd7c6a6e5be4c0e` (shallow clone by `tools/fetch_firmware.sh`) | |
| SOF | sof-bin v2026.09.2 (from `tools/fetch_firmware.sh`) | |

The build ran the container steps of `kernel/build_kernel.sh` directly on an Ubuntu VM (no Docker there), with `/build` and `/host` laid out as the script expects, `-j8`.

## Results

- `bzImage` (`usb/out/BOOTX64.EFI`): 33,604,608 bytes, sha256 `0ebeced4d97a321ffebf07bb61406208b4153abe4d761f9aad9830386c96c580`. Not committed.
- Modules: 491 in `lib/modules/6.18.21-gbos-decklcd`, `modules.dep` present, `gbos-build-id` `c3fce0f2811094c8246ab347bee08a1be7ba26c82a0f70e49f0b1f4a7b7ac5ef`. Not committed.
- Resolved config: `config-6.18.21-gbos-decklcd` here (sha256 `4b7df0d8f869769496cafb4379e29fd3d12401b285479c5999155bde20edc0d6`); the config embedded in the bzImage is byte-identical.
- Build warnings: 10, all objtool `no-cfi indirect call` (KernelSU hooks among them). No errors.
- QEMU (q35, TCG, `-cpu Skylake-Client`, no KVM): `kernel/isa_emu_test/run_isa_qemu.py` booted this bzImage to its test `/init` and reported 19 PASS, 0 FAIL, `ISA_EMU_TEST_PASS`. That shows the kernel starts on an emulated generic PC; it says nothing about Van Gogh hardware.

### Kconfig findings, now against the pinned tree

After `olddefconfig` in the pinned tree:

- `CRYPTO_DEV_CCP=y`, `CRYPTO_DEV_CCP_DD=y`, `CRYPTO_DEV_SP_PSP=y`, `I2C_DESIGNWARE_AMDPSP=y`: the PSP options resolve once the CCP menu is on, as found earlier from upstream v6.18.
- `BT_HCIBTUSB_RTL=y` gives `BT_RTL=m`.
- Audio: `SND_SOC_AMD_ACP5x=m`, `SND_SOC_AMD_VANGOGH_MACH=m`, `SND_SOC_NAU8821=m`, `SND_SOC_CS35L41_SPI=m`, `SND_SOC_MAX98388=m`.
- Wi-Fi: `RTW88_CORE=m`, `RTW88_8822C=m`, `RTW88_8822CE=m`. Input: `HID_STEAM=m`, `STEAM_FF=y`, `I2C_HID_CORE=m`, `I2C_HID_ACPI=m`, `INPUT_FF_MEMLESS=y`. GPU: `DRM_AMDGPU=m`.
- Two fragment errors the pinned tree exposed, fixed in this commit series: `USB_TYPEC` does not exist (the class is `TYPEC`, now `=m`), and `MMC_SDHCI=y` made `make_stage0_initramfs.sh` stop with `missing module: kernel/drivers/mmc/host/sdhci.ko`, because stage0 ships `sdhci.ko` (now `=m`).
- One script error: `$DECK_I2C_PATCH` was expanded by the host shell inside the container heredoc, so every Deck build ran `git apply --check ""` and stopped.

### Firmware report

`firmware-report-6.18.21-gbos-decklcd.tsv` is `steamdeck/refresh_firmware.sh` output for this module tree against the linux-firmware commit above (names and linux-firmware paths only, no firmware). 633 requests from the Deck driver modules: amdgpu 583, btrtl 48, rtw88_8822c 2.

- Resolved and present in `usb/firmware`: all 11 `amdgpu/vangogh_*` (asd, ce, dmcub, me, mec, mec2, pfp, rlc, sdma, toc, vcn), `rtw88/rtw8822c_fw.bin`, `rtw88/rtw8822c_wow_fw.bin`. The pinned rtw88 asks for the same two names as upstream v6.18.
- Bluetooth: `rtl_bt/rtl8822cu_fw.bin` resolves; `rtl_bt/rtl8822cu_config.bin` resolves through linux-firmware's WHENCE link to `rtl_bt/rtl8761bu_config.bin`.
- 16 UNRESOLVED, none a Van Gogh or RTL8822C name: amdgpu `aldebaran_cap`, `cyan_skillfish_gpu_info`, `gc_11_0_0_toc`, `gc_11_0_3_mes`, `ip_discovery`, `navi12_cap`, `sienna_cichlid_cap`, `vega10_cap`; btrtl `rtl8723cs_cg_*`, `rtl8723cs_vf_*`, `rtl8723ds_*`, `rtl8852bs_*` (config and fw each).
- Not covered by the report: firmware a driver loads by a name it builds at run time rather than declaring with `MODULE_FIRMWARE`, such as the CS35L41 amp tuning files. `usb/firmware/cirrus` holds 1009 `cs35l41` files from linux-firmware; which one a Deck requests is unknown until it runs.

## Still unverified

No boot on a Deck, no hardware inventory, no firmware load, no audio, Wi-Fi, Bluetooth, input, display or suspend test. The PSP arbitration patch compiles; whether it is right on hardware is still a hypothesis. No USB test image was assembled here: `tools/make_gbos86_image.sh` needs Docker and the Android partitions, which this VM does not have. `steamdeck/make_usb_test_image.sh --check-only` passed on this build.
