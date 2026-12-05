# nerves_system_uck_g2

Nerves system for the Ubiquiti UniFi Cloud Key Gen2 (UCK-G2), work in progress.

## Hardware

| Part | Details |
|---|---|
| SoC | Qualcomm APQ8053 (msm8953), 8× Cortex-A53 |
| RAM / storage | 2 GB, 32 GB eMMC with the Ubiquiti Android-style GPT |
| Ethernet | ASIX AX88179 on the dwc3 SuperSpeed lanes only |
| Ethernet power | PMI8950 SMBCHG OTG boost (VBUS) |
| LEDs | TI LP5562 on BLSP2 I2C (`i2c_5`), channels 2 (blue) and 3 (white) |
| Display | 160×60 OLED on `spi_3`, no mainline driver |
| Debug UART | header J22, 3.3 V, `ttyMSM0` at 115200 |
| Reset button | TLMM GPIO 93, active low |

## Boot chain

Stock Qualcomm LK (`aboot`) → lk2nd (`boot` partition, offset 0) → Android boot image at
`boot` + 512 KiB with `Image.gz`, appended DTB and initramfs.

The stock LK ships unlocked (`devinfo`: `is_unlocked=1`) and boots unsigned images. It selects
the appended DTB by `qcom,msm-id = <304 0>` and `qcom,board-id = <0xfa 0x01>`.

lk2nd loads a 64-bit kernel at `0x80000000`, the DTB at `0x83400000` and the ramdisk at
`0x83600000`, so the kernel `image_size` has to stay below 52 MiB.

## Patches

| Patch | Purpose |
|---|---|
| `patches/linux/0001` | regulator driver for the SMBCHG OTG boost (`qcom,pmi8950-smbchg-otg`) |
| `patches/linux/0002` | msm8953 USB3 QMP PHY (`qcom,msm8953-qmp-usb3-phy`), tables from the downstream init sequence |
| `patches/linux/0003` | device tree `apq8053-ubiquiti-uck-g2.dts` |
| `patches/lk2nd/0001` | lk2nd device entry with the Ubiquiti board ID |

Kernel: Linux 6.18.66. lk2nd: msm8916-mainline/lk2nd `09fb57e`.

## eMMC layout

The GPT stays unchanged. Planned use of the Ubiquiti partitions:

| Partition | Size | Use |
|---|---|---|
| `boot` (p42) | 64 MiB | lk2nd, boot images A/B, U-Boot environment |
| `recovery` (p43) | 64 MiB | Ubiquiti recovery, unchanged |
| `rootfs` (p44) | 2 GiB | rootfs A |
| `persist` (p45) | 1 GiB | unchanged |
| `overlay` (p46) | 6 GiB | rootfs B |
| `appdata` (p47) | 19 GiB | `/data` |

Holding the reset button for about 5 s at power-on boots the Ubiquiti recovery from
`recovery`, which accepts a UniFi OS firmware upload over its web UI.

## Bring-up

`bringup/` holds the test setup used before the Nerves system existed:

- `uck_g2_bringup.config`: kernel config fragment on top of arm64 `defconfig`
- `initramfs/init`: one-shot init that lights the LEDs, starts telnetd after a DHCP lease,
  stores diagnostics at `boot` + 48 MiB and writes the stock boot image back after 5 minutes
  unless `/tmp/stay` exists
- `mk-testboot.sh`: assembles `testboot.img` inside a Debian container
