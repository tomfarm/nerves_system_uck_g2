# nerves_system_uck_g2

<p align="center">
  <a href="https://store.ui.com/us/en/products/uck-g2"><img src="https://cdn.ecomm.ui.com/products/0b60d883-78c9-45a0-9b52-e997d42a509e/020f15b4-3bfd-4948-8f7a-64985581a0fb.png" alt="Ubiquiti UniFi Cloud Key Gen2 (UCK-G2)" width="280"></a>
  <a href="https://store.ui.com/us/en/products/uck-g2-plus"><img src="https://cdn.ecomm.ui.com/products/9310ab00-4fe7-46cb-872a-5077ffdd3d0d/d02a5340-e36b-4816-8470-d0761fd557db.png" alt="Ubiquiti UniFi Cloud Key Gen2 Plus (UCK-G2-PLUS)" width="280"></a>
</p>

<p align="center">
  <a href="https://store.ui.com/us/en/products/uck-g2">UniFi Cloud Key Gen2</a> (<a href="https://techspecs.ui.com/unifi/physical-security/uck-g2">tech specs</a>) &middot;
  <a href="https://store.ui.com/us/en/products/uck-g2-plus">UniFi Cloud Key Gen2 Plus</a> (<a href="https://techspecs.ui.com/unifi/physical-security/uck-g2-plus">tech specs</a>)
</p>

This is a Nerves system for the Ubiquiti
[UniFi Cloud Key Gen2](https://store.ui.com/us/en/products/uck-g2) (UCK-G2,
now sold as CloudKey) and the
[UniFi Cloud Key Gen2 Plus](https://store.ui.com/us/en/products/uck-g2-plus)
(UCK-G2-PLUS, sold as CloudKey+). Both boards use a Qualcomm APQ8053 with
32 GB of eMMC, and the system runs mainline Linux 6.18 with A/B firmware
updates through lk2nd. Both models share the same partition offsets. The boot
image carries both device trees, and lk2nd picks the one matching the board
ID, so one firmware image built with `MIX_TARGET=uck_g2` runs on either model.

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

We tested this on one UCK-G2 and one UCK-G2-PLUS: initial installation, an OTA
update from slot A to slot B, and, on the UCK-G2, a restore from a backup.

## Installing Nerves on a Cloud Key

On your Mac you need `fwup`, `unzip`, `nc`, and Apple's `container` CLI. The
script uses `container` once, to fetch a static busybox.

The Cloud Key has to run its stock UniFi OS after a factory reset and sit in
the same /24 network as your Mac. Its bootloader has to be unlocked; it is out
of the box, and `bin/uck-install` checks `devinfo` before it writes anything.
Your Nerves firmware also has to accept your Mac's SSH key, as in any Nerves
project with `nerves_ssh`, because step 5 logs in over SSH.

Update UniFi OS before you install Nerves. The Ubiquiti recovery that stays on
the unit comes from the installed UniFi OS version. The 2.4.8 recovery accepts
uploads of at most 512 MB, while a current `.bin` is 835–900 MB. The
recoveries from 5.1.33 and 6.1.7 accept 2048 MB.

On the stock firmware you log in over SSH as `root`. UniFi OS 2.4.8 accepts
the password `ubnt`, while UniFi OS 3 and later reject it, so set an SSH
password first:

1. Open `https://<stock-ip>` and set up the console locally without a UniFi
   cloud account, choosing a password for the local account.
2. Wait for the console to restart and install updates.
3. Log in again at `https://<stock-ip>`, open Control Plane → Console, enable
   SSH, and set the SSH password. You can use the same password as the local
   account.

Run `bin/uck-install` to start the installation. On UniFi OS 3 and later, pass
the SSH password in `UCK_PASSWORD`, and pass `--yes` if you want to skip the
confirmation prompt:

```bash
bin/uck-install [--yes] <stock-ip> <firmware.fw> [backup-dir]
UCK_PASSWORD='<password>' bin/uck-install <stock-ip> <firmware.fw>
```

`bin/uck-install` runs in five steps:

1. The script checks the board ID, the bootloader unlock state, and the
   partition offsets against `fwup.conf`, then asks for confirmation unless
   you passed `--yes`.
2. It writes a backup to `<backup-dir>/<mac>`, which defaults to
   `./uck-backups/<mac without colons>`. The backup contains `sbl1`, `aboot`,
   `devinfo`, `boot`, `recovery`, `misc`, `splash`, both GPT copies, the stock
   rootfs (p44), the Bluetooth firmware, and `unit.txt` with the model, UniFi
   OS version, MAC, and SoC serial. The script checks each file with SHA-256
   against the unit, and if a backup directory for that unit already exists,
   it renames the old one with a timestamp first.
3. It writes lk2nd and an installer boot image to `boot`, then reboots the
   unit. The installer image combines the kernel from your `.fw` file with a
   busybox initramfs built from `bringup/installer/init` that runs DHCP and
   telnet on port 23.
4. It locates the installer by the unit's MAC in the /24 of the stock IP, then
   copies `overlay` (p46) and `appdata` (p47) into the backup as gzip images
   and checks them with SHA-256. The unit reads about 25 GiB for this, and in
   our runs the resulting images came out to 0.5–0.9 GB and 20–50 MB. Next,
   the script writes the firmware with `bringup/install-over-telnet.sh`, which
   renders the `complete` task into a sparse image on your Mac, copies only
   the written regions, and checks each region by reading it back.
5. It waits for Nerves to come up on SSH, copies the Bluetooth firmware to
   `/data/firmware`, and reboots the unit.

An installation takes about 20 minutes per unit. Most of that time goes into
step 4.

The script prints a notice telling you to keep the backup after step 2 and
again at the end. That directory holds your unit's UniFi OS and configuration,
so copy it off the Mac you installed from. The repository's `.gitignore`
excludes `uck-backups/`.

The script also takes two extra options:

- `--resume <installer-ip> <firmware.fw> <unit-backup-dir>` continues from
  step 4 on a unit that is already running the installer.
- `--build-installer <firmware.fw> <out.img>` writes only the installer boot
  image.

## Using the system in an application

Add the dependency to `mix.exs` (`example/uck_demo` points to it with
`path: "../.."`):

```elixir
{:nerves_system_uck_g2, github: "tomfarm/nerves_system_uck_g2", runtime: false, targets: :uck_g2}
```

Build your application with `MIX_TARGET=uck_g2`. Mix fetches prebuilt system
artifacts from the GitHub releases of `tomfarm/nerves_system_uck_g2`, as
configured in `artifact_sites` in `mix.exs`.

The application partition is `/data`. It is an f2fs filesystem on p47 mounted
at `/root`, with `/data` pointing there.

After the first installation, you update firmware over the network like on any
other Nerves device, with `mix upload` or `ssh -s <ip> fwup < firmware.fw`.
Your application must call `Nerves.Runtime.validate_firmware/0` once it comes
up; otherwise lk2nd reverts to the previous slot on the second boot after an
update.

For a complete application, see `example/uck_demo` below.

## Back to UniFi OS

You can restore UniFi OS from either of two sources:

1. Use your unit's own backup in `uck-backups/<mac>`. It holds that unit's
   UniFi OS and configuration and does not depend on Ubiquiti.
2. Use a UniFi OS `.bin` from Ubiquiti, as long as Ubiquiti still offers the
   firmware. Ubiquiti's update API lists releases with their download link and
   SHA-256 (replace `UCKP` with `UCKG2` for the Gen2):

   ```
   https://fw-update.ui.com/api/firmware?filter=eq~~platform~~UCKP&filter=eq~~channel~~release&sort=-version
   ```

Run `bin/uck-install` with `--restore` and point it at either a backup
directory or a `.bin` file:

```bash
bin/uck-install [--yes] --restore <nerves-ip> <firmware.fw> <unit-backup-dir | UniFi-OS.bin>
```

The `<firmware.fw>` argument can be any Nerves firmware for `uck_g2`, because
the script only takes the installer kernel from it. Nerves writes the
installer into its inactive slot and reboots into it with
`nerves_fw_validated=0`. If the installer does not come up, a power cycle
brings you back to Nerves. If the unit is already running the installer with
telnet on port 23, the script starts from there.

A backup has to match the unit's MAC and SoC serial recorded in `unit.txt`. A
`.bin` has to match the model, so the script checks `UCKG2` or `UCKP` in its
header against the board ID. When restoring from a `.bin`, the script extracts
only the `boot` and `rootfs` sections whose eMMC offsets match the stock GPT,
and it never writes `sbl1`, `devcfg`, or `recovery`.

The script writes `rootfs-p44.img`, then `overlay.img.gz` and `appdata.img.gz`
when they are present, and `boot.img` last so the stock kernel goes back over
lk2nd. It checks each write by reading it back, reboots the unit, and waits
for stock SSH to come up.

When there are no overlay and appdata images, which is the case for a `.bin`
or a backup made before v0.2.0, the script zeroes the start of p46 and p47. On
the next boot, the stock initramfs finds no `overlay` label and recreates
`overlay`, `appdata`, and `persist` with `mkfs.ext4`, as after a factory
reset. The unit's UniFi configuration is then gone.

We tested restoring from a backup on the UCK-G2 using a pre-v0.2.0 backup,
which brought it back to UniFi OS 2.4.8 in factory state in about 5 minutes.
Restoring from a `.bin` is untested on a unit; we only tested extracting the
images from the UCKG2 6.1.7 `.bin`.

Without the script, you can also hold the reset button at power-on, open the
Ubiquiti recovery in a browser, and upload the `.bin`, though that path is
untested.

## Reset button

- While Nerves is running, Linux reports `KEY_RESTART` on the `gpio-keys`
  input device, which is `/dev/input/event1` on both models (`event0` is
  `pm8941_pwrkey`). The system does nothing with it, so your application
  decides what to do, for example with the `input_event` library.
- If you hold the reset button at power-on, lk2nd reads it as volume up and
  boots the `recovery` partition (p43), which holds the Ubiquiti recovery that
  Nerves never writes. That recovery takes a DHCP address (falling back to
  `192.168.1.30`), shows the address on the display, and serves a web page on
  port 80 for uploading a UniFi OS `.bin`. This is untested on a unit so far.
- If you do not hold the reset button at power-on, lk2nd boots Nerves.

## SATA on the Plus

The UCK-G2-PLUS has an ASMedia ASM1153E USB3-to-SATA bridge (`174c:1153`) on a
TI USB3 hub alongside the AX88179. Drive power goes through GPIO 101, and the
drive spins up on PoE power only; otherwise the stock firmware reports "bad
USB-C power".

The kernel command line carries `usb-storage.quirks=174c:1153:u` to disable
UAS. Under UAS, the first read command after attach times out after 30 s and
triggers a device reset. With `usb-storage`, the disk appears about 6.5 s
after boot, and we measured 288 MiB/s sequential read with a Samsung 850 EVO
250 GB.

`drivetemp` cannot read the drive temperature behind a USB bridge because
there is no ATA information VPD page. `smartctl -d sat` can read it, though
`smartctl` is not part of the system.

The system never mounts or formats the disk, so your application handles that
at runtime. Mounting at boot through erlinit does not work because erlinit
runs its mounts before `/dev/sda` exists, and without PoE power the drive does
not spin up at all. Your application has to wait for the device node and mount
it once it appears. Because the root filesystem is read-only, put the mount
point under `/data` or `/tmp`.

The kernel can mount ext4, f2fs, and vfat filesystems. The system includes
busybox `mount`, the f2fs tools and, since v0.3.0, the ext4 tools from
e2fsprogs. The system has no partitioning tools and no `/dev/disk/by-*` links:

| Included | Not included |
|---|---|
| `mount`, `umount` (busybox) | `blkid`, `sfdisk` |
| `mkfs.f2fs`, `fsck.f2fs` | `/dev/disk/by-*` |
| `mkfs.ext4`, `e2fsck`, `tune2fs` | |

A disk from UniFi OS has four partitions: `sda1` for swap, `sda2` for var
(ext4), `sda3` for db (ext4), and `sda4` for data (ext4). You can mount those
ext4 partitions and check them with `e2fsck`.

For your own data, format the disk as f2fs. Because the system has no
partitioning tool such as `sfdisk`, you can format the whole disk once without
a partition table. This erases everything on the drive, including any old
UniFi data:

```elixir
System.cmd("mkfs.f2fs", ["-f", "-l", "ssd", "/dev/sda"])
```

Add a task like `MyApp.SSD` to your application's supervision tree to wait for
`/dev/sda` and mount it at `/data/ssd`:

```elixir
defmodule MyApp.SSD do
  @moduledoc "Mounts the SATA disk of the Cloud Key Gen2 Plus at /data/ssd once it appears."
  use Task, restart: :transient

  @device "/dev/sda"
  @mountpoint "/data/ssd"

  def start_link(_), do: Task.start_link(&run/0)

  defp run do
    wait_for(@device, 30)
    File.mkdir_p!(@mountpoint)
    {_, 0} = System.cmd("mount", ["-t", "f2fs", "-o", "noatime", @device, @mountpoint])
  end

  defp wait_for(_path, 0), do: exit(:no_disk)

  defp wait_for(path, tries) do
    if File.exists?(path), do: :ok, else: (Process.sleep(1000); wait_for(path, tries - 1))
  end
end
```

To mount one of the old UniFi partitions instead, pass for example `/dev/sda4`
with `-t ext4 -o ro,noload`, which mounts it read-only without replaying the
journal.

`/dev/sda` is the SATA disk as long as no USB disk is attached to the second
USB-C port; with one attached, the order can change. To be sure you have the
internal drive, check that the link `/sys/block/sda` points to a path through
`2-1.2`, which is the hub port of the SATA bridge.

## Samba

Since v0.3.0 the system includes Samba 4.24.6 from Buildroot, so an
application can share the SATA disk over SMB, Time Machine included.
`rootfs.squashfs` grows from 13 to 29 MB. Samba installs these programs:

| Program | Use |
|---|---|
| `/usr/sbin/smbd` | SMB server |
| `/usr/bin/smbpasswd`, `/usr/bin/pdbedit` | set and list passwords |
| `/usr/bin/smbstatus` | connected clients and open shares, as text only; this build has no `--json` |
| `/usr/bin/smbclient` | test logins |

The VFS modules `fruit`, `streams_xattr` and `catia` for macOS and Time
Machine are in `/usr/lib/samba/vfs`. f2fs stores the extended attributes that
`streams_xattr` writes.

The system starts no Samba daemon and has no `smb.conf`. The root filesystem
is read-only, so your application writes the configuration to `/data` and
points every Samba directory there:

```ini
[global]
  server role = standalone server
  disable netbios = yes
  smb ports = 445
  multicast dns register = no
  private dir = /data/samba/private
  lock directory = /data/samba/lock
  state directory = /data/samba/state
  cache directory = /data/samba/cache
  pid directory = /tmp/samba
  ncalrpc dir = /tmp/samba/ncalrpc
  username map = /data/samba/users.map
  vfs objects = catia fruit streams_xattr
  fruit:metadata = stream
  fruit:model = TimeCapsule8,119

[TimeMachine]
  path = /data/ssd/timemachine
  valid users = root
  read only = no
  fruit:time machine = yes
  fruit:time machine max size = 160G
```

Nerves has no user account besides root. A username map with the line
`root = backup` lets the Mac log in as `backup`. `smbpasswd -c
/data/samba/smb.conf -s -a root` sets the password and reads it twice from
stdin.

Start smbd under MuonTrap once the disk is mounted:

```elixir
MuonTrap.Daemon.start_link(
  "/usr/sbin/smbd",
  ["--foreground", "--no-process-group", "--debug-stdout", "--configfile=/data/samba/smb.conf"],
  log_output: :info
)
```

The system has no Avahi, so announce the server with `mdns_lite`. With these
three services a Mac lists the server in the Finder sidebar and offers it as a
Time Machine destination. `adVN` has to match the share name:

```elixir
config :mdns_lite,
  services: [
    %{protocol: "smb", transport: "tcp", port: 445},
    %{
      protocol: "adisk",
      transport: "tcp",
      port: 9,
      txt_payload: ["sys=waMa=0,adVF=0x100", "dk0=adVN=TimeMachine,adVF=0x82"]
    },
    %{protocol: "device-info", transport: "tcp", port: 9, txt_payload: ["model=TimeCapsule8,119"]}
  ]
```

Tested on a UCK-G2-PLUS with a whole-disk f2fs: macOS finds the server as a
Time Machine destination and connects over SMB 3.1.1. A full Time Machine
backup is untested.

## Bluetooth firmware

Qualcomm's WCNSS firmware is not part of this system. `bin/uck-install` copies
it from `/lib/firmware` in the stock rootfs to `/data/firmware`. If you
installed a unit another way, copy these files by hand:

```
/data/firmware/wcnss.mdt
/data/firmware/wcnss.b00 … wcnss.b12
/data/firmware/wlan/prima/WCNSS_qcom_wlan_nv.bin
```

The kernel looks in `/root/firmware` via `firmware_class.path=/root/firmware`,
and `/usr/sbin/wcnss-start` runs from erlinit `--pre-run-exec` to start the
core once `/root` is mounted. `hci0` comes up about 13 s after boot.

## Boot chain and eMMC layout

At boot, the stock unlocked Qualcomm LK (`aboot`), which boots unsigned
images, loads lk2nd from `boot` + 0, and lk2nd then boots the Android boot
image of the active slot.

The GPT stays unchanged, and `fwup.conf` writes to fixed offsets:

| Partition | Use |
|---|---|
| `boot` (p42) | lk2nd (512 KiB), U-Boot environment (128 KiB at +512 KiB), boot image A (+1 MiB), boot image B (+32 MiB) |
| `recovery` (p43) | Ubiquiti recovery, never written |
| `rootfs` (p44) | rootfs A (squashfs) |
| `persist` (p45) | never written |
| `overlay` (p46) | rootfs B (squashfs) |
| `appdata` (p47) | `/root` (f2fs) |

lk2nd boots whichever slot `nerves_fw_active` points to. An upgrade sets
`nerves_fw_validated=0`, and on the first boot lk2nd marks `nerves_fw_booted`.
If the firmware is still unvalidated on the next boot, lk2nd reverts to the
other slot. Applications call `Nerves.Runtime.validate_firmware/0` once they
run. Upgrades write only the boot image and the rootfs, never lk2nd.

## Building the system and lk2nd

You build the system on an Apple Silicon Mac with Apple's `container` CLI,
since Nerves builds Buildroot inside a container. Your host OTP version has to
match the target (OTP 29, listed in `.tool-versions`):

```bash
mix deps.get
mix compile
```

To rebuild `lk2nd/lk2nd.img`, run `lk2nd/build.sh`, which builds lk2nd
`09fb57e` with `lk2nd/patches` inside a Debian container. The image is checked
into the repository.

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

`example/uck_demo` is a Nerves application that runs on both models and serves
a Phoenix LiveView page on port 80 (also announced over mDNS as `_http._tcp`).
The page heading is the model name from the device tree, and the page shows
the display text with a live preview, LED brightness, Bluetooth LE devices
heard in the last minute through BlueHeron over an HCI socket transport, the
SATA disk of the Plus, and system facts.

The Cloud Key also advertises over Bluetooth LE as `UCK-<serial>` with a GATT
service to write the display text and LED brightness and to read a status
line. Writes require an encrypted link, and the pairing code appears on the
front display.

The SATA part is `UckDemo.Disk` (`lib/uck_demo/disk.ex`), a working version of
the approach in "SATA on the Plus". It waits up to 30 s for `/dev/sda` on the
hub port of the SATA bridge, mounts a whole-disk f2fs read-write at
`/data/ssd`, and mounts ext4 partitions as UniFi OS leaves them read-only at
`/data/ssd/<partition>`. It never formats the disk. The page shows each volume
with its file system, mount point, and usage; on a UCK-G2, or a Plus without
PoE, it says that there is no disk.

See `example/uck_demo/README.md` for instructions on building it.
