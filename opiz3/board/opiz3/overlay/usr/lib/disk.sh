# Partitions of the boot microSD (sourced by init scripts).
#   p1 BOOT (FAT)   p2 rootfs   p3 userdata   p4 REC (recordings, from 1 GiB)
UD=$(blkid -L userdata 2>/dev/null)
case "$UD" in
    *p3) DISK=${UD%p3} ;;
    *)   DISK=/dev/mmcblk0 ;;
esac
P=p; case "$DISK" in /dev/sd*) P= ;; esac
BOOTDEV=${DISK}${P}1
UDDEV=${DISK}${P}3
RECDEV=${DISK}${P}4
REC_START=2097152   # sectors = 1 GiB; the image always ends before this
