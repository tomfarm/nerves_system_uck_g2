#!/bin/sh
# Rebuilds lk2nd/lk2nd.img from the pinned lk2nd commit plus lk2nd/patches.
# Needs the Apple `container` CLI; the build runs in a Debian container
# because lk2nd is 32-bit ARM code built with arm-none-eabi-gcc.
set -eu

LK2ND_REPO=https://github.com/msm8916-mainline/lk2nd.git
LK2ND_COMMIT=09fb57ef012501522968e8c90d9fd5903301a4bb

here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

git -C "$work" init -q src
git -C "$work/src" fetch -q --depth 1 "$LK2ND_REPO" "$LK2ND_COMMIT"
git -C "$work/src" checkout -q FETCH_HEAD
for p in "$here"/patches/*.patch; do
	git -C "$work/src" apply "$p"
done

container run --rm -v "$work/src:/src" -w /src debian:trixie sh -c '
	export DEBIAN_FRONTEND=noninteractive
	apt-get update -qq
	apt-get install -y -qq make python3 gcc-arm-none-eabi device-tree-compiler libfdt-dev >/dev/null
	make -j"$(nproc)" TOOLCHAIN_PREFIX=arm-none-eabi- \
		LK2ND_VERSION=uck-g2-'"${LK2ND_COMMIT%"${LK2ND_COMMIT#???????}"}"' \
		LK2ND_QCDTBS="" LK2ND_ADTBS="apq8053-ubiquiti-uck-g2.dtb apq8053-ubiquiti-uck-g2-plus.dtb" \
		LK2ND_NERVES_AB=1 lk2nd-msm8953
'

cp "$work/src/build-lk2nd-msm8953/lk2nd.img" "$here/lk2nd.img"
shasum -a 256 "$here/lk2nd.img"
