# Changelog

## v0.3.0

* Samba 4.24.6 (`BR2_PACKAGE_SAMBA4`): `smbd`, `smbpasswd`, `pdbedit`,
  `smbstatus`, `smbclient` and the VFS modules `fruit`, `streams_xattr` and
  `catia` for macOS and Time Machine. `rootfs.squashfs` grows from 13 to 29 MB
* Samba depends on e2fsprogs, so the system now includes `mkfs.ext4`, `e2fsck`
  and `tune2fs`
* `README.md`: new section "Samba" on the configuration under `/data`, running
  smbd under MuonTrap and announcing it over mDNS as a Time Machine
  destination; the disk tool table in "SATA on the Plus" lists the ext4 tools

## v0.2.1

* The system itself (kernel, device trees, lk2nd, installer) is unchanged from
  v0.2.0; v0.2.1 republishes the artifact because `README.md` is part of the
  artifact checksum
* `README.md`: new part in "SATA on the Plus" on how an application waits for
  and mounts the disk, which disk tools the system has (busybox `mount`,
  `mkfs.f2fs`, `fsck.f2fs`; no `mkfs.ext4`, `e2fsck`, `blkid`, `sfdisk`), and
  formatting the disk as f2fs
* Example app: `UckDemo.Disk` mounts a whole-disk f2fs read-write at
  `/data/ssd` and ext4 partitions from UniFi OS read-only; the page lists the
  volumes with usage, and the heading carries the model name from the device
  tree

## v0.2.0

* UniFi Cloud Key Gen2 Plus (UCK-G2-PLUS, board ID `<0xfa 0>`): own device
  tree with the SATA bay power (GPIO 101), hub VBUS (GPIO 102), second USB-C
  port (GPIO 118) and backup battery lines (GPIO 103/104); the boot image
  carries both DTBs, lk2nd has an entry for both boards
* Reset held at power-on boots the Ubiquiti recovery (p43) instead of lk2nd's
  fastboot mode
* SATA disk of the Plus through `usb-storage`; `usb-storage.quirks=174c:1153:u`
  turns UAS off for the ASM1153E, whose first command under UAS times out
* USB Attached SCSI for other USB disks
* `bin/uck-install` accepts the Plus, takes the stock password from
  `UCK_PASSWORD` and logs in with keyboard-interactive
* `bin/uck-install` also backs up overlay (p46) and appdata (p47), records
  the SoC serial and keeps an earlier backup of the unit
* `bin/uck-install --restore` writes UniFi OS back from the unit backup or
  from a UniFi OS `.bin` of Ubiquiti

## v0.1.0

First version.

* Linux 6.18.66 with patches for the PMI8950 OTG boost, the msm8953 USB3 PHY,
  the SP8110 display, WCNSS Bluetooth timing, CPU frequency scaling (CPR4,
  APCS clock, QFPROM) and the hardware RNG
* lk2nd with Nerves A/B slot selection and automatic revert of unvalidated
  firmware
* rootfs A/B and `/root` (f2fs) in the stock eMMC partitions, GPT unchanged
* Bluetooth through `btqcomsmd`, firmware from `/root/firmware`
* APSS watchdog, thermal throttling, microSD, rack I2C bus
