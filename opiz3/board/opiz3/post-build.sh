#!/bin/sh
# Assemble the recorder on top of Buildroot's rootfs:
#  1) common scripts from the Luckfox b17 overlay (same repo),
#  2) Orange Pi specific files (board/opiz3/overlay) on top.
set -e
T="$1"
BOARD_DIR="$(cd "$(dirname "$0")" && pwd)"
LF="${BR2_EXTERNAL_REC_PATH}/../project/cfg/BoardConfig_IPC/overlay/overlay-lte-recorder"
[ -d "$LF" ] || { echo "Luckfox overlay not found: $LF"; exit 1; }

for f in \
	etc/init.d/S40eth etc/init.d/S50wg etc/init.d/S60net etc/init.d/S80httpd \
	etc/init.d/S90recorder etc/init.d/S92nassync etc/init.d/S93heartbeat \
	etc/ntp.conf \
	usr/bin/recorder.sh usr/bin/nassync.sh usr/bin/heartbeat.sh usr/bin/status \
	usr/lib/recstat.sh \
	www/index.html www/cgi-bin/action.cgi www/cgi-bin/format.cgi www/cgi-bin/lte_log.cgi \
	www/cgi-bin/queue.cgi www/cgi-bin/snapshot.cgi www/cgi-bin/status.cgi
do
	mkdir -p "$T/$(dirname "$f")"
	cp "$LF/$f" "$T/$f"
done

cp -a "$BOARD_DIR/overlay/." "$T/"

# --- adapt the common scripts
# arm64 has no "Serial" in /proc/cpuinfo: board code comes from /usr/bin/boardcode
sed -i 's|^CODE=rec-.*|CODE=$(boardcode)|' "$T/usr/bin/nassync.sh" "$T/usr/bin/heartbeat.sh"
# FFmpeg 5+ renamed the RTSP socket timeout option
sed -i 's/-stimeout /-timeout /' "$T/usr/bin/recorder.sh"
# no OLED on this board; the card is the boot card
sed -i '/data-do="oled_restart"/d; s|<h2>microSD</h2>|<h2>Записи (microSD)</h2>|' "$T/www/index.html"
sed -i 's/Немає картки/Розділ записів не знайдено/' "$T/www/index.html"

# --- read-only root: persistent bits live on /userdata
mkdir -p "$T/userdata" "$T/mnt/sdcard" "$T/boot"
rm -rf "$T/etc/dropbear"
ln -sfn /userdata/dropbear "$T/etc/dropbear"
# Buildroot's DHCP on eth0 is not wanted (eth0 = camera, static)
printf 'auto lo\niface lo inet loopback\n' > "$T/etc/network/interfaces"

chmod 755 "$T"/etc/init.d/S* "$T"/www/cgi-bin/*; for f in recorder.sh nassync.sh heartbeat.sh status boardcode sd_format.sh; do chmod 755 "$T/usr/bin/$f"; done
echo "Recorder files installed: $(cat "$T/etc/recorder-version")"
