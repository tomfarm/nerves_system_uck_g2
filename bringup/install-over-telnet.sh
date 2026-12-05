#!/bin/sh
# First install of a Nerves .fw on a UCK-G2 that runs the bring-up test kernel
# (telnet on port 23, eMMC not mounted). Later updates go through Nerves.
#
#   install-over-telnet.sh <firmware.fw> <device-ip>
#
# fwup renders the "complete" task into a sparse disk image on the host; only
# the regions that task writes are copied to the device, staged in /tmp,
# checksummed, written with dd and read back.
set -eu

fw=$1
ip=$2
port=9002

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

tel() {
	{ sleep 1; printf '%s\n' "$1"; sleep "${2:-2}"; } | nc "$ip" 23 | LC_ALL=C tr -cd '\12\40-\176'
}

# Rounds a byte size up to whole 4 KiB blocks, in 512-byte sectors.
sectors() {
	echo $(( ($1 + 4095) / 4096 * 8 ))
}

fw_size() {
	unzip -l "$fw" "data/$1" | awk -v f="data/$1" '$4 == f { print $1 }'
}

fwup -a -i "$fw" -t complete -d "$work/disk.img" -q

boot_sectors=$(sectors "$(fw_size boot-a.img)")
rootfs_sectors=$(sectors "$(fw_size rootfs.img)")

# name offset sectors (offsets from fwup.conf)
cat > "$work/regions" <<EOF
lk2nd 1708032 1024
env 1709056 256
boot_a 1710080 $boot_sectors
boot_b_clear 1773568 256
rootfs_a 1970176 $rootfs_sectors
rootfs_b_clear 8388608 256
app_clear 20971520 256
EOF

while read -r name offset count; do
	dd if="$work/disk.img" of="$work/$name" bs=512 skip="$offset" count="$count" 2>/dev/null
	want=$(shasum -a 256 "$work/$name" | cut -d' ' -f1)
	echo "$name: $count sectors at $offset"

	# busybox nc drops the connection at EOF on its stdin, so keep stdin open.
	tel "setsid sh -c 'sleep 120 | nc -l -p $port > /tmp/$name' </dev/null >/dev/null 2>&1 &" 1 > /dev/null
	sleep 1
	nc -w 3 "$ip" "$port" < "$work/$name"
	sleep 1

	staged=$(tel "sha256sum /tmp/$name" 3 | grep -oE '^[0-9a-f]{64}' || true)
	if [ "$staged" != "$want" ]; then
		echo "  staged checksum mismatch ($staged != $want)" >&2
		exit 1
	fi

	tel "dd if=/tmp/$name of=/dev/mmcblk0 bs=4096 seek=$((offset / 8)) conv=fsync 2>/dev/null; rm /tmp/$name" 5 > /dev/null
	got=$(tel "echo 3 > /proc/sys/vm/drop_caches; dd if=/dev/mmcblk0 bs=4096 skip=$((offset / 8)) count=$((count / 8)) 2>/dev/null | sha256sum" 5 | grep -oE '^[0-9a-f]{64}' || true)
	if [ "$got" != "$want" ]; then
		echo "  written checksum mismatch ($got != $want)" >&2
		exit 1
	fi
	echo "  ok $want"
done < "$work/regions"

echo "all regions written; reboot with: reboot -f"
