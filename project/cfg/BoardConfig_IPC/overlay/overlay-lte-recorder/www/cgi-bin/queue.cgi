#!/bin/sh
# Upload queue for the status page. File sizes come from ls -l (busybox wc -c reads
# the whole file!), the result is cached for 20 s and only one instance runs at a time.
REC=/mnt/sdcard/rec; MAX=100; C=/tmp/q.json
printf 'Content-Type: application/json\r\nCache-Control: no-store\r\n\r\n'
now=$(date +%s)
if [ -f $C ] && [ $((now - $(cat /tmp/q.ts 2>/dev/null || echo 0))) -lt 20 ]; then cat $C; exit 0; fi
if ! mkdir /tmp/q.lock 2>/dev/null; then cat $C 2>/dev/null || echo '{"pending":0,"pending_bytes":0,"files":[]}'; exit 0; fi
trap 'rmdir /tmp/q.lock 2>/dev/null' EXIT INT TERM
if ! cd "$REC" 2>/dev/null; then echo '{"pending":0,"pending_bytes":0,"files":[]}' > $C; cat $C; exit 0; fi
cur=$(cat /tmp/rec.current 2>/dev/null); up=""; done=0
[ -f /tmp/nas.current ] && read up done total < /tmp/nas.current
touch .sent
ls -l */*.mkv 2>/dev/null | awk '{print $NF" "$5}' > /tmp/q.all
if [ -s .sent ]; then awk 'NR==FNR{s[$0]=1;next} !($1 in s)' .sent /tmp/q.all; else cat /tmp/q.all; fi \
  | grep -v "^${cur:-//none//} " > /tmp/q.pend
n=$(wc -l < /tmp/q.pend); bytes=$(awk '{s+=$2} END{printf "%.0f", s}' /tmp/q.pend)
today=$(date +%F); sent_today=$(grep -c "^$today/" .sent); last=$(tail -n 1 .sent)
{
  printf '{"pending":%d,"pending_bytes":%s,"sent_today":%d,"last_sent":"%s","recording":"%s","files":[' \
    "$n" "${bytes:-0}" "${sent_today:-0}" "$last" "$cur"
  sep=""
  head -n $MAX /tmp/q.pend | while read f s; do
    if [ "$f" = "$up" ]; then st=uploading; d=$done; else st=waiting; d=0; fi
    printf '%s{"name":"%s","size":%s,"state":"%s","done":%s}' "$sep" "$f" "${s:-0}" "$st" "${d:-0}"
    sep=,
  done
  echo ']}'
} > $C.t && mv $C.t $C
echo $now > /tmp/q.ts
cat $C
