# UckDemo

`UckDemo` is a Nerves application for the UniFi Cloud Key Gen2 and Gen2 Plus.
It serves a Phoenix LiveView page on port 80 (also announced over mDNS as
`_http._tcp`) with the model name from the device tree as the page heading:

- Display text in three console fonts, rendered into `/dev/fb0`, with a live
  preview
- Brightness of the blue and white front LED
- Bluetooth LE devices heard in the last minute, with signal strength, name,
  or manufacturer
- Bluetooth LE peripheral advertising as `UCK-<serial>` with a GATT service to
  write the display text and LED brightness and to read a status line (writes
  need an encrypted link, and the pairing code appears on the front display)
- SATA disk of the Plus, showing each volume with its file system, mount
  point, and usage (on a UCK-G2, or a Plus without PoE, the page says that
  there is no disk)
- System facts, including kernel, firmware slot, uptime, and memory

Changes reach every open browser through PubSub. The application confirms a
new firmware with `Nerves.Runtime.validate_firmware/0` once the web UI runs.

Bluetooth uses
[BlueHeron](https://github.com/tomfarm/blue_heron/tree/hci-socket-transport)
with the `BlueHeron.HCI.Transport.HCISocket` transport, which connects to the
kernel's `hci0` through an HCI user channel socket.

## SATA disk

`UckDemo.Disk` (`lib/uck_demo/disk.ex`) waits up to 30 s for `/dev/sda` on the
hub port of the SATA bridge, mounts a whole-disk f2fs read-write at
`/data/ssd`, and mounts ext4 partitions as UniFi OS leaves them read-only at
`/data/ssd/<partition>`. It never formats the disk.

To use the disk for your own data, format it once as f2fs from IEx on the
device. This erases the disk, including old UniFi data:

```elixir
System.cmd("mkfs.f2fs", ["-f", "-l", "ssd", "/dev/sda"])
```

After a reboot, `UckDemo.Disk` mounts it read-write at `/data/ssd`.

## Build

The system is a path dependency (`../..`):

```bash
export MIX_TARGET=uck_g2
mix deps.get
mix firmware
```

On the host (`MIX_TARGET` unset), the page runs on port 4010, with
`_build/fake_hw` standing in for the LED and framebuffer files.

The fonts in `priv/fonts` are the Linux console fonts from `lib/fonts`
(GPL-2.0).
