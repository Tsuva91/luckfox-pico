#!/bin/sh
# Build boot files + empty userdata partition, then the SD card image.
set -e
BOARD_DIR="$(dirname "$0")"
GENIMAGE_TMP="${BUILD_DIR}/genimage.tmp"

cat > "${BINARIES_DIR}/extlinux.conf" <<EOF
default rec
timeout 1
label rec
	kernel /Image
	fdt /sun50i-h618-orangepi-zero3.dtb
	append root=PARTUUID=52454330-02 rootfstype=ext4 rootwait ro console=ttyS0,115200 panic=10 loglevel=4
EOF

[ -f "${BINARIES_DIR}/allwinner/sun50i-h618-orangepi-zero3.dtb" ] && cp "${BINARIES_DIR}/allwinner/sun50i-h618-orangepi-zero3.dtb" "${BINARIES_DIR}/"
rm -f "${BINARIES_DIR}/userdata.ext4"
"${HOST_DIR}/sbin/mkfs.ext4" -q -F -L userdata -m 0 "${BINARIES_DIR}/userdata.ext4" 64M

rm -rf "${GENIMAGE_TMP}"
genimage \
	--rootpath "${TARGET_DIR}" \
	--tmppath "${GENIMAGE_TMP}" \
	--inputpath "${BINARIES_DIR}" \
	--outputpath "${BINARIES_DIR}" \
	--config "${BOARD_DIR}/genimage.cfg"

VER=$(cat "${TARGET_DIR}/etc/recorder-version" | tr ' ' '-')
gzip -c -6 "${BINARIES_DIR}/sdcard.img" > "${BINARIES_DIR}/rec-opiz3-${VER}.img.gz"
ls -l "${BINARIES_DIR}/sdcard.img" "${BINARIES_DIR}/rec-opiz3-${VER}.img.gz"
