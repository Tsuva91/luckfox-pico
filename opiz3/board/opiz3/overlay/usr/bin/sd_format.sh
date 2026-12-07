#!/bin/sh
# Erase the recordings partition (p4, ext4). Called from the web admin, runs in background.
# S30sdcard pauses while /tmp/sd_format.lock exists and remounts afterwards.
. /usr/lib/disk.sh
MNT=/mnt/sdcard
LOG=/tmp/sd_format.log
LOCK=/tmp/sd_format.lock
REC=/etc/init.d/S90recorder

[ -e "$LOCK" ] && { echo "already running" >>"$LOG"; exit 1; }
touch "$LOCK"; trap 'rm -f "$LOCK"' EXIT
: >"$LOG"
say() { echo "$(date '+%H:%M:%S') $*" >>"$LOG"; }

[ -b "$RECDEV" ] || { say "ERROR: no recordings partition"; echo FAIL >>"$LOG"; exit 1; }

[ -x "$REC" ] && { say "Stopping recording"; $REC stop >>"$LOG" 2>&1; sleep 2; }
/etc/init.d/S92nassync stop >/dev/null 2>&1
# keep the settings backup
cp -r /userdata/. /tmp/ud.bak 2>/dev/null

say "Unmounting $MNT"
sync
grep -q " $MNT " /proc/mounts && { umount "$MNT" 2>>"$LOG" || umount -l "$MNT" 2>>"$LOG"; }

say "Formatting $RECDEV as ext4"
if ! mkfs.ext4 -q -F -L REC -m 0 -T largefile "$RECDEV" >>"$LOG" 2>&1; then
    say "ERROR: format failed"; echo FAIL >>"$LOG"
    [ -x "$REC" ] && $REC start >>"$LOG" 2>&1
    exit 1
fi

rm -f "$LOCK"
say "Waiting for remount"
i=0
while ! grep -q " $MNT " /proc/mounts && [ $i -lt 60 ]; do sleep 1; i=$((i+1)); done
if grep -q " $MNT " /proc/mounts; then
    mkdir -p "$MNT/userdata.bak" && cp -r /tmp/ud.bak/. "$MNT/userdata.bak/" && rm -rf /tmp/ud.bak
    [ -x "$REC" ] && { say "Starting recording"; $REC start >>"$LOG" 2>&1; }
    /etc/init.d/S92nassync start >/dev/null 2>&1
    say "Done: $(df -h "$MNT" | awk 'NR==2{print $4 " free of " $2}')"
    echo DONE >>"$LOG"
else
    say "ERROR: partition did not mount"; echo FAIL >>"$LOG"
fi
