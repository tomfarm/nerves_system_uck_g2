#!/bin/sh
# Builds build/testboot.img inside the uckbuild container: mainline Image.gz
# with appended DTB plus the one-shot initramfs that carries the stock image.
set -eu

W=/work
KOUT=${KOUT:-/root/kout}
K=$KOUT/arch/arm64/boot
R=$W/build/initramfs-root
STOCK_SIZE=11075584

# lk2nd loads the kernel at 0x80000000 and the DTB at 0x83400000.
image_size=$(od -An -t u8 -j 16 -N 8 "$K/Image" | tr -d " ")
if [ "$image_size" -ge $((0x3400000)) ]; then
	echo "kernel image_size $image_size exceeds 52 MiB" >&2
	exit 1
fi
echo "kernel image_size $image_size"

rm -rf "$R"
mkdir -p "$R"
head -c "$STOCK_SIZE" "$W/backup/boot.img" > "$R/stock-boot.img"

# gen_init_cpio creates /dev/console without root privileges.
cat > "$R/list" <<EOF
dir /bin 755 0 0
dir /etc 755 0 0
dir /dev 755 0 0
dir /proc 755 0 0
dir /sys 755 0 0
dir /tmp 1777 0 0
nod /dev/console 600 0 0 c 5 1
file /bin/busybox /bin/busybox 755 0 0
file /init $W/bringup/initramfs/init 755 0 0
file /etc/udhcpc.script $W/bringup/initramfs/etc/udhcpc.script 755 0 0
file /stock-boot.img $R/stock-boot.img 644 0 0
EOF
"$KOUT/usr/gen_init_cpio" "$R/list" | gzip -9 > "$W/build/initramfs.cpio.gz"
cat "$K/Image.gz" "$K/dts/qcom/apq8053-ubiquiti-uck-g2.dtb" > "$W/build/Image.gz-dtb"

mkbootimg \
	--kernel "$W/build/Image.gz-dtb" \
	--ramdisk "$W/build/initramfs.cpio.gz" \
	--base 0x80000000 --kernel_offset 0x8000 --ramdisk_offset 0x1000000 \
	--tags_offset 0x100 --pagesize 4096 \
	--cmdline "console=ttyMSM0,115200n8 earlycon regulator_ignore_unused clk_ignore_unused pd_ignore_unused" \
	-o "$W/build/testboot.img"

ls -l "$W/build/Image.gz-dtb" "$W/build/initramfs.cpio.gz" "$W/build/testboot.img"
