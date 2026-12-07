#!/bin/sh
# Writes an Android boot image (header v0) for lk2nd.
#
#   mkbootimg.sh <kernel with appended dtb> <cmdline> <output> [ramdisk]
#
# Load addresses match the stock UCK-G2 boot.img. Without a ramdisk the image
# carries a single zero byte, because the stock aboot rejects an empty one.
set -eu

kernel=$1
cmdline=$2
output=$3
ramdisk=${4:-}

PAGE_SIZE=4096

le32() {
	v=$1
	printf "$(printf '\\%03o\\%03o\\%03o\\%03o' \
		$((v & 255)) $(((v >> 8) & 255)) $(((v >> 16) & 255)) $(((v >> 24) & 255)))"
}

pad_to_page() {
	rem=$(($1 % PAGE_SIZE))
	[ "$rem" -eq 0 ] || head -c $((PAGE_SIZE - rem)) /dev/zero
}

if [ ${#cmdline} -ge 512 ]; then
	echo "mkbootimg.sh: cmdline longer than 511 bytes" >&2
	exit 1
fi

kernel_size=$(wc -c < "$kernel")
if [ -n "$ramdisk" ]; then
	ramdisk_size=$(wc -c < "$ramdisk")
else
	ramdisk_size=1
fi
header_size=1632

{
	printf 'ANDROID!'
	le32 "$kernel_size"
	le32 $((0x80008000))
	le32 "$ramdisk_size"
	le32 $((0x81000000))
	le32 0
	le32 $((0x80f00000))
	le32 $((0x80000100))
	le32 "$PAGE_SIZE"
	le32 0
	le32 0
	head -c 16 /dev/zero
	printf '%s' "$cmdline"
	head -c $((512 - ${#cmdline})) /dev/zero
	head -c 32 /dev/zero
	head -c 1024 /dev/zero
	pad_to_page "$header_size"
	cat "$kernel"
	pad_to_page "$kernel_size"
	if [ -n "$ramdisk" ]; then cat "$ramdisk"; else head -c 1 /dev/zero; fi
	pad_to_page "$ramdisk_size"
} > "$output"
