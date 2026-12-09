# nerves_system_uck_g2

Nerves system for the Ubiquiti UniFi Cloud Key Gen2 (UCK-G2) and Gen2 Plus
(UCK-G2-PLUS): Qualcomm APQ8053, 32 GB eMMC, mainline Linux 6.18, A/B
firmware updates through lk2nd. Both models use the same partition offsets;
the boot image carries both device trees and lk2nd picks the one matching
the board ID. One firmware runs on both; `MIX_TARGET` is `uck_g2`.

## Hardware support

| Part | Details | Status |
|---|---|---|
| CPU | 8× Cortex-A53, 652.8–1804.8 MHz, `schedutil`, CPR4 voltages from the fuses | works |
| RAM / eMMC | 2 GB (UCK-G2, board ID `<0xfa 1>` / `000000fa00000001`, UniFi `UCKG2`) or 3 GB (UCK-G2-PLUS, board ID `<0xfa 0>` / `000000fa00000000`, UniFi `UCKP`), 32 GB eMMC with the Ubiquiti GPT | works |
| Ethernet | ASIX AX88179 on the dwc3 SuperSpeed lanes; VBUS from the PMI8950 OTG boost (Plus: GPIO 102, TI USB3 hub) | works |
| SATA (Plus) | 2.5" SATA bay, ASMedia ASM1153E USB3-to-SATA bridge (`174c:1153`) on the hub, `/dev/sda` through `usb-storage` (UAS off, see below), power GPIO 101, spins up on PoE only; 288 MiB/s sequential read with a Samsung 850 EVO 250 GB | works |
| Second USB-C (Plus) | hub port 3, 5 V through GPIO 118 | enabled |
| Bluetooth | WCNSS (Pronto) with WCN3680, `hci0` through `btqcomsmd` | works, needs firmware |
| Display | Visionox SP8110, 160×60, 4-bit grey, `/dev/fb0` (`fb_sp8110`) | works |
| LEDs | LP5562, `/sys/class/leds/{blue,white}` | works |
| Reset button | TLMM GPIO 93, `KEY_RESTART` on `gpio-keys` (`/dev/input/event1`); held at power-on boots Ubiquiti recovery (untested) | works |
| microSD | `sdhc_2`, card detect GPIO 133, `mmcblk1` | enabled |
| Watchdog | APSS watchdog, `/dev/watchdog0`, used by `nerves_heart` | works |
| Hardware RNG | Qualcomm PRNG, `/dev/hwrng` | works |
| Thermal | tsens, 9 zones, CPU throttling | works |
| Rack connector | I2C `i2c_7` (rack controller at 0x51), GPIO 44 and 46 | bus enabled, pinout unknown |
| USB-C | power input only | no charger driver, use PoE |
| Battery | PMI8950 charger and fuel gauge; Plus: backup lines GPIO 103/104 held high as in the vendor kernel | no driver |

Tested on one UCK-G2 and one UCK-G2-PLUS: install, OTA update from slot A to
slot B, and restore from a backup (UCK-G2).

## Installing Nerves on a Cloud Key

Host requirements: macOS with `fwup`, `unzip`, `nc` and the Apple `container`
CLI (used once to fetch a static busybox).

Unit requirements: stock UniFi OS after a factory reset, in the same /24 as
the host, with an unlocked bootloader (stock state; `bin/uck-install` checks
`devinfo`). The Nerves firmware must accept the host's SSH key (step 5 logs
in over SSH), as in any Nerves project with `nerves_ssh`.

Update UniFi OS before installing Nerves. The Ubiquiti recovery that stays on
the unit comes from the installed UniFi OS version: the 2.4.8 recovery takes
uploads of at most 512 MB, while a current `.bin` is 835–900 MB. The
recoveries of 5.1.33 and 6.1.7 take 2048 MB.

Stock SSH login uses user `root`. UniFi OS 2.4.8 accepts password `ubnt`. On
UniFi OS 3 and later `ubnt` is rejected; set the SSH password first:

1. Open `https://<stock-ip>` and set the console up locally without a UniFi
   cloud account, with a password for the local account.
2. The console restarts and installs updates.
3. Log in again at `https://<stock-ip>`, open Control Plane → Console, enable
   SSH and set the SSH password (may be the same as the local account's).

Run `bin/uck-install` (pass the SSH password in `UCK_PASSWORD` on UniFi OS 3
and later; `--yes` skips the confirmation question):

```bash
bin/uck-install [--yes] <stock-ip> <firmware.fw> [backup-dir]
UCK_PASSWORD='<password>' bin/uck-install <stock-ip> <firmware.fw>
```

Steps of the script:

1. Check the board ID, the bootloader unlock and the partition offsets
   against `fwup.conf`; ask for confirmation unless `--yes` is given.
2. Back up to `<backup-dir>/<mac>` (default
   `./uck-backups/<mac without colons>`): `sbl1`, `aboot`, `devinfo`, `boot`,
   `recovery`, `misc`, `splash`, both GPT copies, the stock rootfs (p44), the
   Bluetooth firmware, and `unit.txt` (model, UniFi OS version, MAC, SoC
   serial). Each file is verified with SHA-256 against the unit. An existing
   backup directory of the same unit is renamed with a timestamp first.
3. Write lk2nd and an installer boot image (kernel from the `.fw`, busybox
   initramfs from `bringup/installer/init`: DHCP and telnet on port 23) to
   `boot` and reboot.
4. Find the installer by the unit's MAC in the /24 of the stock IP. Copy
   `overlay` (p46) and `appdata` (p47) as gzip images into the backup
   (SHA-256 checked; the unit reads about 25 GiB, the images were 0.5–0.9 GB
   and 20–50 MB). Write the firmware with `bringup/install-over-telnet.sh`:
   it renders the `complete` task into a sparse image on the host, copies
   only the written regions and checks each by read-back.
5. Wait for Nerves on SSH, copy the Bluetooth firmware to `/data/firmware`,
   and reboot.

Measured duration: about 20 minutes per unit, most of it step 4.

The script prints a notice to keep the backup after step 2 and at the end.
The backup directory holds UniFi OS and its configuration of that unit; keep
a copy off the machine that ran the install. The repository's `.gitignore`
excludes `uck-backups/`.

Additional options:

- `--resume <installer-ip> <firmware.fw> <unit-backup-dir>` continues from
  step 4 on a unit that already runs the installer.
- `--build-installer <firmware.fw> <out.img>` writes only the installer boot
  image.

## Using the system in an application

Add the dependency in `mix.exs` (`example/uck_demo` uses `path: "../.."`):

```elixir
{:nerves_system_uck_g2, github: "tomfarm/nerves_system_uck_g2", runtime: false, targets: :uck_g2}
```

Build with `MIX_TARGET=uck_g2`. Prebuilt system artifacts are fetched from
the GitHub releases of `tomfarm/nerves_system_uck_g2` (`artifact_sites` in
`mix.exs`).

`/data` is the application partition (f2fs on p47, mounted at `/root`;
`/data` points there).

After the first installation, firmware updates go over the network like on
any Nerves device (`mix upload`, or `ssh -s <ip> fwup < firmware.fw`).

Applications must call `Nerves.Runtime.validate_firmware/0` once they run;
otherwise lk2nd returns to the previous slot on the second boot after an
update.

For a complete application, see `example/uck_demo` below.

## Back to UniFi OS

Sources for a restore:

1. The unit's own backup (`uck-backups/<mac>`), which holds this unit's
   UniFi OS and its configuration and does not depend on Ubiquiti.
2. A UniFi OS `.bin` from Ubiquiti, as long as Ubiquiti offers the firmware.
   Ubiquiti's update API lists releases with download link and SHA-256
   (replace `UCKP` with `UCKG2` for the Gen2):

   ```
   https://fw-update.ui.com/api/firmware?filter=eq~~platform~~UCKP&filter=eq~~channel~~release&sort=-version
   ```

Run:

```bash
bin/uck-install [--yes] --restore <nerves-ip> <firmware.fw> <unit-backup-dir | UniFi-OS.bin>
```

`<firmware.fw>` is any Nerves firmware for `uck_g2`; it only provides the
kernel of the installer. Nerves writes the installer into its inactive slot
and reboots into it with `nerves_fw_validated=0`; if the installer does not
come up, a power cycle returns to Nerves. If the unit already runs the
installer (telnet on port 23), the script starts there.

A backup must match the unit's MAC and SoC serial (from `unit.txt`); a
`.bin` must match the model (`UCKG2` or `UCKP` in its header against the
board ID). From a `.bin` the script extracts the `boot` and `rootfs`
sections whose eMMC offsets match the stock GPT; it never writes `sbl1`,
`devcfg` or `recovery`.

The script writes `rootfs-p44.img`, `overlay.img.gz` and `appdata.img.gz`
when present, and `boot.img` last (stock kernel over lk2nd), each checked by
read-back, then reboots and waits for the stock SSH.

Without overlay and appdata images (a `.bin`, or a backup made before
v0.2.0) the script zeroes the start of p46 and p47. The stock initramfs then
finds no `overlay` label and recreates overlay, appdata and persist with
`mkfs.ext4`, as after a factory reset. The unit's UniFi configuration is
then gone.

Restore from a backup is tested on the UCK-G2 (from a pre-v0.2.0 backup;
result: UniFi OS 2.4.8 in factory state, about 5 minutes). Restore from a
`.bin` is untested on a unit; only the extraction from the UCKG2 6.1.7
`.bin` is tested.

Without the script: hold reset at power-on, open the Ubiquiti recovery in a
browser and upload the `.bin` (untested).

## Reset button

- While Nerves runs: Linux reports `KEY_RESTART` on the input device named
  `gpio-keys` (`/dev/input/event1` on both models; `event0` is
  `pm8941_pwrkey`). The system does nothing with it; the application decides,
  for example with the `input_event` library.
- Held at power-on: lk2nd reads it as volume up and boots the `recovery`
  partition (p43), the Ubiquiti recovery, which Nerves never writes. The
  recovery takes a DHCP address (fallback `192.168.1.30`), shows it on the
  display and serves a web page on port 80 for uploading a UniFi OS `.bin`.
  Untested on a unit so far.
- Without the reset button, lk2nd boots Nerves.

## SATA on the Plus

The UCK-G2-PLUS has an ASMedia ASM1153E USB3-to-SATA bridge (`174c:1153`) on
a TI USB3 hub together with the AX88179. Drive power goes through GPIO 101;
the drive spins up on PoE power only (stock firmware reports "bad USB-C
power" otherwise).

The kernel command line carries `usb-storage.quirks=174c:1153:u`. Under UAS
the first read command after attach times out (30 s, then a device reset);
with `usb-storage` the disk appears 6.5 s after boot. Measured: 288 MiB/s
sequential read with a Samsung 850 EVO 250 GB.

The system never mounts or formats the disk; the application decides. A disk
from UniFi OS has `sda1` swap, `sda2` var (ext4), `sda3` db (ext4) and
`sda4` data (ext4).

`drivetemp` cannot read the temperature behind a USB bridge (no ATA
information VPD page); `smartctl -d sat` can (not part of the system).

## Bluetooth firmware

Qualcomm's WCNSS firmware is not part of this system. `bin/uck-install`
copies it from the stock rootfs (`/lib/firmware`) to `/data/firmware`. On a
unit installed another way, copy these files by hand:

```
/data/firmware/wcnss.mdt
/data/firmware/wcnss.b00 … wcnss.b12
/data/firmware/wlan/prima/WCNSS_qcom_wlan_nv.bin
```

The kernel looks there (`firmware_class.path=/root/firmware`), and
`/usr/sbin/wcnss-start` (erlinit `--pre-run-exec`) starts the core once
`/root` is mounted. `hci0` comes up about 13 s after boot.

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
`nerves_fw_validated=0`; lk2nd marks the first boot in `nerves_fw_booted`
and reverts to the other slot on the next boot if the firmware is still
unvalidated. Applications call `Nerves.Runtime.validate_firmware/0` once
they run. Upgrades write the boot image and rootfs only, never lk2nd.

## Building the system and lk2nd

Building the system runs on an Apple Silicon Mac with the Apple `container`
CLI (Nerves builds Buildroot in a container). Host OTP must match the target
(OTP 29, see `.tool-versions`):

```bash
mix deps.get
mix compile
```

`lk2nd/build.sh` rebuilds `lk2nd/lk2nd.img` from lk2nd `09fb57e` plus
`lk2nd/patches` in a Debian container; the image is checked in.

## Patches

| Patch | Source |
|---|---|
| `patches/linux/0001` OTG boost regulator for the PMI8950 | this project |
| `patches/linux/0002` msm8953 USB3 QMP PHY | this project, tables from the vendor device tree |
| `patches/linux/0003` board device trees (G2, Plus, shared dtsi), `msm8953-cpufreq.dtsi` | this project; the dtsi from nixos-cloudkey-gen2 |
| `patches/linux/0004`–`0015` display driver, Bluetooth timing, CPU frequency scaling, QFPROM, hardware RNG | [nixos-cloudkey-gen2](https://github.com/johnpwhite/nixos-cloudkey-gen2) (UCK-G2-PLUS), origin noted in each patch |
| `lk2nd/patches/0001` device entries, board IDs `<250 1>` (G2) and `<250 0>` (Plus), reset at power-on boots the recovery | this project |
| `lk2nd/patches/0002` Nerves A/B slot selection and revert | this project |

## Example application

`example/uck_demo` is a Nerves application with a Phoenix LiveView page on
port 80: display text with preview, LED brightness, a Bluetooth LE device
list (BlueHeron with an HCI socket transport) and system facts.
