#!/bin/sh

set -e

FWUP_CONFIG=$NERVES_DEFCONFIG_DIR/fwup.conf
# usb-storage.quirks: under UAS the ASM1153E SATA bridge of the Plus lets the
# first read command time out (30 s); usb-storage attaches the disk in 1 s.
CMDLINE="console=ttyMSM0,115200n8 rootfstype=squashfs ro rootwait clk_ignore_unused pd_ignore_unused regulator_ignore_unused firmware_class.path=/root/firmware panic=5 usb-storage.quirks=174c:1153:u"

# lk2nd boots boot-a.img or boot-b.img; they differ only in the root device.
# lk2nd picks the appended DTB whose qcom,board-id matches the unit (G2 or Plus).
cat "$BINARIES_DIR/Image.gz" "$BINARIES_DIR/apq8053-ubiquiti-uck-g2.dtb" \
	"$BINARIES_DIR/apq8053-ubiquiti-uck-g2-plus.dtb" > "$BINARIES_DIR/Image.gz-dtb"
"$NERVES_DEFCONFIG_DIR/mkbootimg.sh" "$BINARIES_DIR/Image.gz-dtb" "$CMDLINE root=/dev/mmcblk0p44" "$BINARIES_DIR/boot-a.img"
"$NERVES_DEFCONFIG_DIR/mkbootimg.sh" "$BINARIES_DIR/Image.gz-dtb" "$CMDLINE root=/dev/mmcblk0p46" "$BINARIES_DIR/boot-b.img"

# Run the common post-image processing for nerves
$BR2_EXTERNAL_NERVES_PATH/board/nerves-common/post-createfs.sh $TARGET_DIR $FWUP_CONFIG
