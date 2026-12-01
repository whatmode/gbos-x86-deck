# SD image first-boot services

Install these in the rootfs as part of the image build, only when packaging the dedicated SD image:

- `steamdeck/sd-firstboot-growroot.sh` -> `/usr/local/sbin/gbos-sd-firstboot-growroot` (mode 0755)
- `steamdeck/gbos-sd-growroot.service` -> `/etc/systemd/system/gbos-sd-growroot.service`
- `steamdeck/gbos-sd-zram.sh` -> `/usr/local/sbin/gbos-sd-zram` (mode 0755)
- `steamdeck/gbos-sd-zram.service` -> `/etc/systemd/system/gbos-sd-zram.service`
- create marker `/etc/gbos-sd-image` in image rootfs
- enable services with `systemctl enable gbos-sd-growroot.service gbos-sd-zram.service`

Install image-build runtime dependencies into the rootfs: `cloud-utils-growpart` (provides `growpart`), `e2fsprogs` (provides `resize2fs`/`mkswap`), and `util-linux` (provides `zramctl`/`swapon`). Ensure the kernel supports zram and the selected compression algorithm. These scripts are untested on the Deck and must be validated in a disposable image. Root partition must be ext4 and the root device must be a partition (not a loop/root overlay). The resize unit intentionally fails rather than guessing a disk if the root partition relationship cannot be identified. Review zram algorithm support on the target kernel before release.
