# Changelog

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
