# nerves_system_uck_g2

Nerves system for the Ubiquiti UniFi Cloud Key Gen2 (UCK-G2) and Gen2 Plus
(UCK-G2-PLUS): Qualcomm APQ8053, mainline Linux 6.18, A/B firmware updates
through lk2nd. One firmware runs on both; `MIX_TARGET` is `uck_g2`.

## Hardware support

| Part | Details | Status |
|---|---|---|
| CPU | 8× Cortex-A53, 652.8–1804.8 MHz, `schedutil`, CPR4 voltages from the fuses | works |
| RAM / eMMC | 2 GB (Plus: 3 GB), 32 GB eMMC with the Ubiquiti GPT | works |
| Ethernet | ASIX AX88179 on the dwc3 SuperSpeed lanes; VBUS from the PMI8950 OTG boost (Plus: GPIO 102, TI USB3 hub) | works |
| SATA (Plus) | ASMedia ASM1153E USB3-to-SATA bridge on the hub, `/dev/sda` through `usb-storage` (UAS off, see below), power GPIO 101, spins up on PoE only; 288 MiB/s read with a Samsung 850 EVO | works |
| Second USB-C (Plus) | hub port 3, 5 V through GPIO 118 | enabled |
| Bluetooth | WCNSS (Pronto) with WCN3680, `hci0` through `btqcomsmd` | works, needs firmware (below) |
| Display | Visionox SP8110, 160×60, 4-bit grey, `/dev/fb0` (`fb_sp8110`) | works |
| LEDs | LP5562, `/sys/class/leds/{blue,white}` | works |
| Reset button | TLMM GPIO 93, `KEY_RESTART` | works |
| microSD | `sdhc_2`, card detect GPIO 133, `mmcblk1` | enabled |
| Watchdog | APSS watchdog, `/dev/watchdog0`, used by `nerves_heart` | works |
| Hardware RNG | Qualcomm PRNG, `/dev/hwrng` | works |
| Thermal | tsens, 9 zones, CPU throttling | works |
| Rack connector | I2C `i2c_7` (rack controller at 0x51), GPIO 44 and 46 | bus enabled, pinout unknown |
| USB-C | power input only | no charger driver, use PoE |
| Battery | PMI8950 charger and fuel gauge; Plus: backup lines GPIO 103/104 held high as in the vendor kernel | no driver |

## Boot chain and eMMC layout

Stock Qualcomm LK (`aboot`, unlocked, boots unsigned images) → lk2nd at
`boot` + 0 → Android boot image of the active slot.

The GPT stays unchanged; `fwup.conf` writes to fixed offsets:

| Partition | Use |
|---|---|
| `boot` (p42) | lk2nd (512 KiB), U-Boot environment (128 KiB at +512 KiB), boot image A (+1 MiB), boot image B (+32 MiB) |
| `recovery` (p43) | Ubiquiti recovery, never written |
| `rootfs` (p44) | rootfs A (squashfs) |
| `persist` (p45) | never written |
| `overlay` (p46) | rootfs B (squashfs) |
| `appdata` (p47) | `/root` (f2fs) |

lk2nd boots the slot in `nerves_fw_active`. An upgrade sets
`nerves_fw_validated=0`; lk2nd marks the first boot in `nerves_fw_booted` and
reverts to the other slot on the next boot if the firmware is still
unvalidated. Applications call `Nerves.Runtime.validate_firmware/0` once they
run. Upgrades write the boot image and rootfs only, never lk2nd.

The reset button:

- **While Nerves runs**, Linux reports `KEY_RESTART` on the input device
  named `gpio-keys` (`/dev/input/event1` on both models; `event0` is
  `pm8941_pwrkey`). The system does nothing with it; the application
  decides, for example with the `input_event` library.
- **Held at power-on**, lk2nd reads it as volume up and boots the
  `recovery` partition (p43), the Ubiquiti recovery, which Nerves never
  writes. The recovery takes a DHCP address (fallback `192.168.1.30`),
  shows it on the display and serves a web page on port 80 for uploading
  a UniFi OS `.bin` (see "Back to UniFi OS"). The recovery of UniFi OS
  2.4.8 takes at most 512 MB, those of 5.1.33 and 6.1.7 take 2048 MB; a
  current `.bin` is 835–900 MB, so update UniFi OS before installing Nerves.

## SATA on the Plus

The kernel command line carries `usb-storage.quirks=174c:1153:u`. Under UAS
the ASM1153E lets the first read command after attach time out (30 s, then a
device reset); with `usb-storage` the disk is there 1 s after the bridge.
The kernel does not touch the disk otherwise: nothing mounts or formats it.
`drivetemp` cannot read the temperature behind a USB bridge (no ATA
information VPD page); `smartctl -d sat` can.

## Bluetooth firmware

The WCNSS firmware is Qualcomm's and not part of this system. Copy it from
the stock root file system (`/lib/firmware`) to `/data/firmware` on the
device:

```
/data/firmware/wcnss.mdt
/data/firmware/wcnss.b00 … wcnss.b12
/data/firmware/wlan/prima/WCNSS_qcom_wlan_nv.bin
```

The kernel looks there (`firmware_class.path=/root/firmware`), and
`/usr/sbin/wcnss-start` (erlinit `--pre-run-exec`) starts the core once
`/root` is mounted. `hci0` comes up about 13 s after boot.

## First installation

`bin/uck-install` installs Nerves over the network on a unit that runs its
stock firmware after a factory reset (SSH as `root`, password `ubnt`). It
needs macOS with `fwup`, `unzip` and the Apple `container` CLI.

UniFi OS 3 and later reject `ubnt`. On those units, enable SSH first:

1. Open `https://<stock-ip>` and set the console up locally, without a UniFi
   cloud account, with a password for the local account.
2. The console restarts and installs updates.
3. Log in again at `https://<stock-ip>`, open Control Plane → Console, enable
   SSH and set the SSH password (it may be the same as the local account's).

```bash
bin/uck-install <stock-ip> <firmware.fw> [backup-dir]
UCK_PASSWORD='<ssh password>' bin/uck-install <stock-ip> <firmware.fw>   # UniFi OS 3 and later
```

The script runs these steps:

1. Check the board ID, the bootloader unlock and the partition offsets
   against `fwup.conf`.
2. Back up `sbl1`, `aboot`, `devinfo`, `boot`, `recovery`, `misc`,
   `splash`, both GPT copies, the stock rootfs and the Bluetooth firmware to
   `backup-dir/<mac>` (default `./uck-backups`), each with a SHA-256 check.
3. Write lk2nd and an installer boot image (kernel from the `.fw`,
   `bringup/installer/init` as initramfs: DHCP and telnet on port 23) to
   `boot` and reboot.
4. Find the installer by the unit's MAC in the /24 of the stock IP, copy
   `overlay` (p46) and `appdata` (p47) as gzip images to the backup
   directory (SHA-256 checked; about 25 GiB read on the unit), and write
   the firmware with `bringup/install-over-telnet.sh`. That script renders
   the `complete` task into a sparse image on the host, copies only the
   written regions and checks each one by read-back.
5. Wait for Nerves on SSH, copy the Bluetooth firmware to `/data/firmware`
   and reboot.

`--resume <installer-ip> <firmware.fw> <unit-backup-dir>` continues from
step 4 on a unit that already runs the installer kernel.
`--build-installer <firmware.fw> <out.img>` writes only the installer boot
image. Later updates go over the network like on any Nerves device.

## Back to UniFi OS

There are two sources for the stock firmware:

1. **The unit's own backup** (preferred). `bin/uck-install` writes it to
   `uck-backups/<mac>` before it touches the eMMC. It holds this unit's UniFi
   OS and its configuration. Keep it, and keep a copy off the machine that
   ran the install: without it, the configuration is gone.
2. **A UniFi OS `.bin` from Ubiquiti**, as long as Ubiquiti offers one. The
   result is a unit in factory state with that UniFi OS version. The update
   API lists the releases with download link and SHA-256, for `UCKG2`
   (Gen2) or `UCKP` (Gen2 Plus):

   ```
   https://fw-update.ui.com/api/firmware?filter=eq~~platform~~UCKP&filter=eq~~channel~~release&sort=-version
   ```

```bash
bin/uck-install --restore <nerves-ip> <firmware.fw> uck-backups/<mac>
bin/uck-install --restore <nerves-ip> <firmware.fw> UCKP-6.1.7.bin
```

A `.bin` also works without this script: hold reset at power-on and upload
it in the Ubiquiti recovery (see the reset button above).

`<firmware.fw>` is any Nerves firmware for `uck_g2`; it only provides the
kernel of the installer. Nerves writes that installer into its inactive slot
and reboots into it with `nerves_fw_validated=0`, so a power cycle after a
failed restore returns to Nerves.

A backup has to match the unit's MAC and SoC serial (`unit.txt`); a `.bin`
has to match the model. From a `.bin` the script takes the `boot` and
`rootfs` sections whose eMMC offsets match the stock GPT, never `sbl1` or
`devcfg`. It writes `rootfs-p44.img`, `overlay.img.gz` and `appdata.img.gz`
when present, and `boot.img` last (stock kernel over lk2nd), each checked by
read-back, then waits for the stock SSH.

Without overlay and appdata images (a `.bin`, or a backup made before
v0.2.0) the script zeroes the start of p46 and p47. The stock initramfs
(`mount_init` in `scripts/ubnt-init/apq8053/boot-emmc`) then finds no
`overlay` label and recreates overlay, appdata and persist with `mkfs.ext4`,
as after a factory reset.

## Patches

| Patch | Source |
|---|---|
| `patches/linux/0001` OTG boost regulator for the PMI8950 | this project |
| `patches/linux/0002` msm8953 USB3 QMP PHY | this project, tables from the vendor device tree |
| `patches/linux/0003` board device trees (G2, Plus, shared dtsi), `msm8953-cpufreq.dtsi` | this project; the dtsi from nixos-cloudkey-gen2 |
| `patches/linux/0004`–`0015` display driver, Bluetooth timing, CPU frequency scaling, QFPROM, hardware RNG | [nixos-cloudkey-gen2](https://github.com/johnpwhite/nixos-cloudkey-gen2) (UCK-G2-PLUS), origin noted in each patch |
| `lk2nd/patches/0001` device entries, board IDs `<250 1>` (G2) and `<250 0>` (Plus), reset at power-on boots the recovery | this project |
| `lk2nd/patches/0002` Nerves A/B slot selection and revert | this project |

`lk2nd/build.sh` rebuilds `lk2nd/lk2nd.img` from lk2nd `09fb57e` and these
patches in a Debian container.

## Example

`example/uck_demo` is a Nerves application with a Phoenix LiveView page on
port 80: display text with preview, LED brightness, a Bluetooth LE device list
(BlueHeron with an HCI socket transport) and system facts.
