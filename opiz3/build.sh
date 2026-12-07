#!/bin/sh
# Build the Orange Pi Zero 3 recorder image.
#   ./opiz3/build.sh          full build (first time ~1-1.5 h)
#   ./opiz3/build.sh rebuild  only recorder files + image (after editing scripts)
set -e
EXT=$(cd "$(dirname "$0")" && pwd)
BR=${BR:-$HOME/buildroot}
OUT=${OUT:-$HOME/br-opiz3}
if [ ! -d "$BR" ]; then
    TAG=$(git ls-remote --tags --refs https://github.com/buildroot/buildroot.git \
          | awk -F/ '{print $3}' | grep -E '^20[0-9]{2}\.02(\.[0-9]+)?$' | sort -V | tail -n 1)
    echo "Buildroot LTS: $TAG"
    git clone --depth 1 -b "$TAG" https://github.com/buildroot/buildroot.git "$BR"
fi
chmod +x "$EXT"/board/opiz3/*.sh "$EXT"/board/opiz3/overlay/etc/init.d/* "$EXT"/board/opiz3/overlay/usr/bin/*
if [ ! -f "$OUT/.config" ] || [ "$1" = config ]; then
    make -C "$BR" O="$OUT" BR2_EXTERNAL="$EXT" orangepi_zero3_defconfig
    "$BR/support/kconfig/merge_config.sh" -m -O "$OUT" "$OUT/.config" "$EXT/configs/rec_opiz3.fragment"
    make -C "$BR" O="$OUT" olddefconfig
    for k in BR2_TOOLCHAIN_EXTERNAL_BOOTLIN BR2_TARGET_ROOTFS_EXT2_4 BR2_PACKAGE_UQMI BR2_PACKAGE_FFMPEG \
             BR2_PACKAGE_WIREGUARD_TOOLS BR2_PACKAGE_UTIL_LINUX_FDISK BR2_PACKAGE_UTIL_LINUX_PARTX BR2_LINUX_KERNEL_INTREE_DTS_NAME \
             BR2_TARGET_UBOOT_FORMAT_CUSTOM_NAME BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE BR2_TARGET_UBOOT_CUSTOM_VERSION_VALUE; do
        grep "^$k=" "$OUT/.config" || echo "!! $k missing"
    done
fi
[ "$1" = rebuild ] && rm -rf "$OUT/target/www" "$OUT/target/usr/bin/recorder.sh"
make -C "$OUT" -j"$(nproc)"
ls -l "$OUT"/images/rec-opiz3-*.img.gz
