#!/bin/sh
# Upload closed recordings to the NAS (rsync daemon over the VPN), oldest first.
# The newest file is never touched while recording runs (it is still being written),
# and only files untouched for 2+ minutes and not empty are sent.
CONF=/userdata/recorder.conf; [ -f $CONF ] && . $CONF
REC=${REC_DIR:-/mnt/sdcard/rec}
NAS_HOST=${NAS_HOST:-172.16.99.2}; NAS_PORT=${NAS_PORT:-8873}
CODE=rec-$(awk '/^Serial/{print toupper(substr($3,length($3)-5))}' /proc/cpuinfo)
NAS_USER=${NAS_USER:-$CODE}; NAS_MODULE=${NAS_MODULE:-$NAS_USER}
PASS=${NAS_PASSFILE:-/userdata/nas.pass}
INTERVAL=${NAS_INTERVAL:-60}
BW=${NAS_BWLIMIT:+--bwlimit=$NAS_BWLIMIT}
ST=/tmp/nas.status; CUR=/tmp/nas.current; LOG=/tmp/nas.log
log() { echo "$(date '+%F %T') $*" >> $LOG; [ $(wc -l < $LOG) -gt 300 ] && { tail -n 200 $LOG > $LOG.t; cat $LOG.t > $LOG; rm -f $LOG.t; }; }
[ -f "$PASS" ] && chmod 600 "$PASS"
while :; do
    if [ "$(cat /tmp/sd.status 2>/dev/null)" = ok ] && [ -f "$PASS" ] && cd "$REC" 2>/dev/null; then
        touch .sent
        newest=$(ls -1 */*.mkv 2>/dev/null | tail -n 1)
        grep -q '^rec' /tmp/rec.status 2>/dev/null && skip="$newest" || skip=""
        find . -name '*.mkv' -mmin +2 2>/dev/null | sed 's#^\./##' | sort > /tmp/nas.old
        for f in $(ls -1 */*.mkv 2>/dev/null); do
            [ "$f" = "$skip" ] && continue
            grep -qxF "$f" /tmp/nas.old || continue
            grep -qxF "$f" .sent && continue
            sz=$(ls -l "$f" | awk '{print $5}')
            [ "${sz:-0}" -gt 0 ] || { log "skip empty $f"; continue; }
            echo "$f 0 $sz" > $CUR
            if nice -n 10 rsync -tW --partial --timeout=300 $BW --port=$NAS_PORT --password-file="$PASS" \
                   "$f" "rsync://$NAS_USER@$NAS_HOST/$NAS_MODULE/${f%/*}/" 2>>$LOG; then
                echo "$f" >> .sent; echo "ok $(date +%s)" > $ST
            else
                echo "fail $(date +%s)" > $ST; log "upload failed: $f"; break
            fi
        done
        rm -f $CUR
    fi
    sleep $INTERVAL
done
