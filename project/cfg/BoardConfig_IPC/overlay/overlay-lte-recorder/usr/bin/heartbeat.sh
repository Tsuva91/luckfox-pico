#!/bin/sh
# Every minute: send the board status (status -j) and the upload queue summary to the panel.
# Auth = the same rsync password the board already uses for the NAS.
CONF=/userdata/recorder.conf; [ -f $CONF ] && . $CONF
PANEL_URL=${PANEL_URL:-http://172.16.99.2:8090}
CODE=rec-$(awk '/^Serial/{print toupper(substr($3,length($3)-5))}' /proc/cpuinfo)
NAS_USER=${NAS_USER:-$CODE}
PASS=${NAS_PASSFILE:-/userdata/nas.pass}
while :; do
    if [ -f "$PASS" ]; then
        st=$(status -j 2>/dev/null | tr -d '\n'); [ -n "$st" ] || st='{}'
        q=$(/www/cgi-bin/queue.cgi 2>/dev/null | awk 'f;/^\r?$/{f=1}' | sed 's/"files":\[.*\]/"files":[]/'); [ -n "$q" ] || q='{}'
        up=$(cut -d' ' -f1 /tmp/nas.current 2>/dev/null)
        printf '{"status":%s,"queue":%s,"uploading":"%s"}' "$st" "$q" "$up" > /tmp/hb.json
        curl -s -m 20 -X POST -H "X-Device: $NAS_USER" -H "X-Key: $(cat "$PASS")" \
             -H 'Content-Type: application/json' --data-binary @/tmp/hb.json \
             "$PANEL_URL/api/hb" > /tmp/hb.resp 2>/dev/null || echo '{"ok":false,"error":"no connection"}' > /tmp/hb.resp
    fi
    sleep ${HB_INTERVAL:-60}
done
