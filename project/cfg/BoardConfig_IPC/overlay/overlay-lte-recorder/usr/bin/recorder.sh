#!/bin/sh
# Recorder: camera RTSP main stream -> microSD, MKV segments aligned to the clock.
# Works without internet: the camera is on the local cable, LTE is only for upload/access.
#   /mnt/sdcard/rec/YYYY-MM-DD/HH-MM-SS.mkv
#   /tmp/rec.status   "rec <epoch the current file started>" | "stop <reason>"
#   /tmp/rec.current  file being written, relative to REC_DIR
#   /tmp/rec.log      start/stop/cleanup events
CONF=/userdata/recorder.conf; [ -f $CONF ] && . $CONF
CAM_IP=${CAM_IP:-10.5.4.10}; CAM_USER=${CAM_USER:-admin}
RTSP_MAIN=${RTSP_MAIN:-/Streaming/Channels/101}
RECORD_STREAM=${RECORD_STREAM:-$RTSP_MAIN}
SEGMENT_MIN=${SEGMENT_MIN:-15}
REC_DIR=${REC_DIR:-/mnt/sdcard/rec}
REC_AUDIO=${REC_AUDIO:-aac}          # aac | copy | off   (camera G.711 does not fit MKV -> aac)
SD_MIN_FREE=${SD_MIN_FREE:-10}       # % of the card kept free
ST=/tmp/rec.status; LOG=/tmp/rec.log; CNT=/tmp/rec.restarts
say() { echo "$*" > $ST; }
log() { echo "$(date '+%F %T') $*" >> $LOG; [ $(wc -l < $LOG) -gt 300 ] && { tail -n 200 $LOG > $LOG.t; cat $LOG.t > $LOG; rm -f $LOG.t; }; }
mkdirs() { mkdir -p "$REC_DIR/$(date +%F)" "$REC_DIR/$(date -d @$(( $(date +%s) + 3600 )) +%F)"; }
# newest file by NAME (names are start times; FAT mtimes lag while a file is open)
current() { (cd "$REC_DIR" 2>/dev/null && ls -1 */*.mkv 2>/dev/null | tail -n 1); }
# card full: delete files already uploaded to the NAS first (oldest first),
# files not yet uploaded only if nothing uploaded is left
oldest_victim() {
    (cd "$REC_DIR" || exit
     cur=$(cat /tmp/rec.current 2>/dev/null)
     if [ -s .sent ]; then
         f=$(ls -1 */*.mkv 2>/dev/null | grep -xF -f .sent | grep -vxF "$cur" | head -n 1)
         [ -n "$f" ] && { echo "$f sent"; exit; }
     fi
     f=$(ls -1 */*.mkv 2>/dev/null | grep -vxF "$cur" | head -n 1)
     [ -n "$f" ] && echo "$f unsent")
}
cleanup() {
    while :; do
        use=$(df -P "$REC_DIR" | awk 'NR==2 {gsub("%", "", $5); print $5}')
        [ -n "$use" ] && [ "$use" -lt $((100 - SD_MIN_FREE)) ] && break
        set -- $(oldest_victim)
        [ -n "$1" ] || break
        rm -f "$REC_DIR/$1"; log "deleted $1 (card full, $2)"
        rmdir "$REC_DIR/${1%/*}" 2>/dev/null
    done
}
case $REC_AUDIO in
    off)  A="-map 0:v -an" ;;
    copy) A="-map 0:v -map 0:a? -c:a copy" ;;
    *)    A="-map 0:v -map 0:a? -c:a aac -b:a 32k" ;;
esac
echo 0 > $CNT; recent=""
while :; do
    [ "$(cat /tmp/sd.status 2>/dev/null)" = ok ] || { say "stop SD"; sleep 5; continue; }
    [ -f /tmp/time_ok ] || [ "$(date +%Y)" -ge 2025 ] || { say "stop TIME"; sleep 5; continue; }
    ping -c 1 -W 2 "$CAM_IP" >/dev/null 2>&1 || { say "stop CAM"; sleep 5; continue; }
    # a flapping camera must not produce hundreds of tiny files:
    # more than 5 restarts in 10 minutes -> wait 2 minutes
    now=$(date +%s); keep=""
    for t in $recent; do [ $((now - t)) -lt 600 ] && keep="$keep $t"; done
    recent="$keep"
    if [ $(echo $recent | wc -w) -ge 5 ]; then
        log "camera unstable, pause 2 min"; say "stop CAMERR"; sleep 120; recent=""
    fi
    recent="$recent $now"
    mkdirs
    log "start $RECORD_STREAM"
    ffmpeg -nostdin -hide_banner -loglevel error -fflags +genpts -rtsp_transport tcp -stimeout 10000000 \
        -i "rtsp://$CAM_USER:$CAM_PASS@$CAM_IP:554$RECORD_STREAM" \
        $A -c:v copy -f segment -segment_time $((SEGMENT_MIN * 60)) -segment_atclocktime 1 \
        -reset_timestamps 1 -strftime 1 -segment_format matroska \
        "$REC_DIR/%Y-%m-%d/%H-%M-%S.mkv" 2>>$LOG &
    pid=$!; echo $pid > /tmp/rec.pid
    sleep 3
    while kill -0 $pid 2>/dev/null; do
        c=$(current); echo "$c" > /tmp/rec.current
        n=${c##*/}; n=${n%.mkv}
        [ -n "$c" ] && t=$(date -d "${c%%/*} $(echo $n | tr - :)" +%s 2>/dev/null)
        say "rec ${t:-$(date +%s)}"
        mkdirs; cleanup
        sleep 20
    done
    log "ffmpeg exited"; say "stop RESTART"
    # a segment that got no data at all is useless: drop it
    (cd "$REC_DIR" && for f in $(ls -1 */*.mkv 2>/dev/null | tail -n 2); do
        [ "$(ls -l "$f" | awk '{print $5}')" = 0 ] && rm -f "$f" && log "removed empty $f"; done)
    echo $(( $(cat $CNT 2>/dev/null || echo 0) + 1 )) > $CNT
    sleep 3
done
