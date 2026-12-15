#!/bin/sh
# Boot-phase foreground logger: writes the front app every 2s for ~4 minutes to
# /var/lib/webosbrew/logs/boot-fg.log (persistent). Started by launcher-as-home.sh.
LOGDIR=/var/lib/webosbrew/logs
LOG=$LOGDIR/boot-fg.log
mkdir -p "$LOGDIR"
echo "[$(date -u +%H:%M:%S)] boot-fg start" >>"$LOG"
i=0
while [ "$i" -lt 120 ]; do
  FG=$(luna-send -n 1 -w 3000 luna://com.webos.applicationManager/getForegroundAppInfo '{}' </dev/null 2>/dev/null | sed -n 's/.*"appId":"\([^"]*\)".*/\1/p')
  echo "[$(date -u +%H:%M:%S)] $FG" >>"$LOG"
  i=$((i + 1))
  sleep 2
done
echo "[$(date -u +%H:%M:%S)] boot-fg end" >>"$LOG"
