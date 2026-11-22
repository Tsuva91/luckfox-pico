#!/bin/sh
# Upload queue for the status page.
# Conventions shared with the recorder and the NAS sync script:
#   /mnt/sdcard/rec/YYYY-MM-DD/HHMMSS.mkv  recorded segments
#   /mnt/sdcard/rec/.sent                  one line per uploaded file (path relative to rec/)
#   /tmp/rec.current                       file being recorded right now (not queued yet)
#   /tmp/nas.current                       "<file> <bytes done> <bytes total>" while uploading
REC=/mnt/sdcard/rec
MAX=100
printf 'Content-Type: application/json\r\nCache-Control: no-store\r\n\r\n'
[ -d "$REC" ] || { echo '{"pending":0,"pending_bytes":0,"files":[],"sent_today":0,"last_sent":""}'; exit 0; }
cd "$REC" || exit 0
cur=$(cat /tmp/rec.current 2>/dev/null)
up=""; done=0; total=0
[ -f /tmp/nas.current ] && read up done total < /tmp/nas.current
find . -name '*.mkv' -type f | sed 's#^\./##' | sort > /tmp/q.all
touch .sent 2>/dev/null
grep -v -x -F -f .sent /tmp/q.all 2>/dev/null | grep -v -x -F "${cur:-//none//}" > /tmp/q.pend
n=$(wc -l < /tmp/q.pend)
bytes=$( [ "$n" -gt 0 ] && xargs stat -c %s < /tmp/q.pend | awk '{s+=$1} END{printf "%d", s}' || echo 0)
today=$(date +%F)
sent_today=$(grep -c "^$today/" .sent 2>/dev/null)
last=$(tail -n 1 .sent 2>/dev/null)
printf '{"pending":%d,"pending_bytes":%s,"sent_today":%d,"last_sent":"%s","recording":"%s","files":[' \
    "$n" "${bytes:-0}" "${sent_today:-0}" "$last" "$cur"
head -n $MAX /tmp/q.pend | while read f; do
    s=$(stat -c %s "$f" 2>/dev/null || echo 0)
    if [ "$f" = "$up" ]; then st=uploading; d=$done; else st=waiting; d=0; fi
    printf '%s{"name":"%s","size":%s,"state":"%s","done":%s}' "$sep" "$f" "$s" "$st" "${d:-0}"
    sep=,
done
echo ']}'
rm -f /tmp/q.all /tmp/q.pend
