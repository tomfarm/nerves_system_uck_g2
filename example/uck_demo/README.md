# UckDemo

Nerves application for the UniFi Cloud Key Gen2 with a Phoenix LiveView page
on port 80 (also announced over mDNS as `_http._tcp`):

- display: text in three console fonts, rendered into `/dev/fb0`, with a live preview
- LEDs: brightness of the blue and white front LED
- Bluetooth LE: devices heard in the last minute, with signal strength, name or manufacturer
- system: kernel, firmware slot, uptime, memory

Changes reach every open browser through PubSub. The application confirms a
new firmware with `Nerves.Runtime.validate_firmware/0` once the web UI runs.

Bluetooth uses [BlueHeron](https://github.com/tomfarm/blue_heron/tree/hci-socket-transport)
with the `BlueHeron.HCI.Transport.HCISocket` transport, which talks to the
kernel's `hci0` through an HCI user channel socket.

## Build

The system is a path dependency (`../..`):

```bash
export MIX_TARGET=uck_g2
mix deps.get
mix firmware
```

On the host (`MIX_TARGET` unset) the page runs on port 4010, with
`_build/fake_hw` standing in for the LED and framebuffer files.

The fonts in `priv/fonts` are the Linux console fonts from `lib/fonts`
(GPL-2.0).
