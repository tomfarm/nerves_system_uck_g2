#!/bin/sh

set -e

FWUP_CONFIG=$NERVES_DEFCONFIG_DIR/fwup.conf
CMDLINE="console=ttyMSM0,115200n8 rootfstype=squashfs ro rootwait clk_ignore_unused pd_ignore_unused regulator_ignore_unused firmware_class.path=/root/firmware panic=5"

# lk2nd boots boot-a.img or boot-b.img; they differ only in the root device.
cat "$BINARIES_DIR/Image.gz" "$BINARIES_DIR/apq8053-ubiquiti-uck-g2.dtb" > "$BINARIES_DIR/Image.gz-dtb"
"$NERVES_DEFCONFIG_DIR/mkbootimg.sh" "$BINARIES_DIR/Image.gz-dtb" "$CMDLINE root=/dev/mmcblk0p44" "$BINARIES_DIR/boot-a.img"
"$NERVES_DEFCONFIG_DIR/mkbootimg.sh" "$BINARIES_DIR/Image.gz-dtb" "$CMDLINE root=/dev/mmcblk0p46" "$BINARIES_DIR/boot-b.img"

# Run the common post-image processing for nerves
$BR2_EXTERNAL_NERVES_PATH/board/nerves-common/post-createfs.sh $TARGET_DIR $FWUP_CONFIG
