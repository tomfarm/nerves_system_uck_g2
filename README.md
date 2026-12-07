# nerves_system_uck_g2

Nerves system for the Ubiquiti UniFi Cloud Key Gen2 (UCK-G2): Qualcomm APQ8053,
mainline Linux 6.18, A/B firmware updates through lk2nd. `MIX_TARGET` is `uck_g2`.

## Hardware support

| Part | Details | Status |
|---|---|---|
| CPU | 8× Cortex-A53, 652.8–1804.8 MHz, `schedutil`, CPR4 voltages from the fuses | works |
| RAM / eMMC | 2 GB, 32 GB eMMC with the Ubiquiti GPT | works |
| Ethernet | ASIX AX88179 on the dwc3 SuperSpeed lanes, VBUS from the PMI8950 OTG boost | works |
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
| Battery | PMI8950 charger and fuel gauge | no driver |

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

Holding the reset button for about 5 s at power-on starts the Ubiquiti
recovery, which accepts a UniFi OS firmware upload over its web UI.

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

```bash
bin/uck-install <stock-ip> <firmware.fw> [backup-dir]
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
4. Find the installer by the unit's MAC in the /24 of the stock IP and write
   the firmware with `bringup/install-over-telnet.sh`. That script renders
   the `complete` task into a sparse image on the host, copies only the
   written regions and checks each one by read-back.
5. Wait for Nerves on SSH, copy the Bluetooth firmware to `/data/firmware`
   and reboot.

`--resume <installer-ip> <firmware.fw> <unit-backup-dir>` continues from
step 4 on a unit that already runs the installer kernel.
`--build-installer <firmware.fw> <out.img>` writes only the installer boot
image. Later updates go over the network like on any Nerves device.

## Patches

| Patch | Source |
|---|---|
| `patches/linux/0001` OTG boost regulator for the PMI8950 | this project |
| `patches/linux/0002` msm8953 USB3 QMP PHY | this project, tables from the vendor device tree |
| `patches/linux/0003` board device tree, `msm8953-cpufreq.dtsi` | this project; the dtsi from nixos-cloudkey-gen2 |
| `patches/linux/0004`–`0015` display driver, Bluetooth timing, CPU frequency scaling, QFPROM, hardware RNG | [nixos-cloudkey-gen2](https://github.com/johnpwhite/nixos-cloudkey-gen2) (UCK-G2-PLUS), origin noted in each patch |
| `lk2nd/patches/0001` device entry, board ID `<250 1>` | this project |
| `lk2nd/patches/0002` Nerves A/B slot selection and revert | this project |

`lk2nd/build.sh` rebuilds `lk2nd/lk2nd.img` from lk2nd `09fb57e` and these
patches in a Debian container.

## Example

`example/uck_demo` is a Nerves application with a Phoenix LiveView page on
port 80: display text with preview, LED brightness, a Bluetooth LE device list
(BlueHeron with an HCI socket transport) and system facts.
