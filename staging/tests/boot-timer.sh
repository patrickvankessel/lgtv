#!/bin/sh
# boot-timer.sh <appid> <killpid|-> [max_s] [threshold]
# Kill the app's renderer (if pid given), launch, poll screenshots,
# report when screen content appears (edge energy > threshold).
KEY=/root/lgtv/staging/keys/lgtv_ed25519
TV=192.168.1.184
OUT=/root/lgtv/staging/tests/shots
SSH_OPTS="-i $KEY -o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new"
APP="$1"
KPID="$2"
MAX="${3:-600}"
TH="${4:-4.5}"

if [ -n "$KPID" ] && [ "$KPID" != "-" ]; then
  ssh $SSH_OPTS root@$TV "kill -9 $KPID 2>/dev/null; echo killed $KPID"
  sleep 2
fi

T0=$(date +%s)
ssh $SSH_OPTS root@$TV "luna-send -n 1 -w 8000 luna://com.webos.applicationManager/launch '{\"id\":\"$APP\"}' </dev/null" >/dev/null 2>&1
echo "launched $APP at $(date +%H:%M:%S), waiting for content (threshold $TH)..."

while :; do
  now=$(( $(date +%s) - T0 ))
  if [ "$now" -gt "$MAX" ]; then
    echo "TIMEOUT after ${now}s (still no content)"
    exit 1
  fi
  ssh $SSH_OPTS root@$TV "luna-send -n 1 -w 8000 luna://com.webos.service.capture/executeOneShot '{\"path\":\"/tmp/bt.png\"}' </dev/null" >/dev/null 2>&1
  scp $SSH_OPTS root@$TV:/tmp/bt.png "$OUT/bt-latest.png" >/dev/null 2>&1
  edge=$(python3 /root/lgtv/staging/tests/edge.py "$OUT/bt-latest.png" 2>/dev/null)
  echo "t=${now}s edge=$edge"
  if [ -n "$edge" ] && awk "BEGIN{exit !($edge > $TH)}"; then
    cp "$OUT/bt-latest.png" "$OUT/booted-$APP.png" 2>/dev/null
    echo "CONTENT at ~${now}s (edge=$edge) — saved booted-$APP.png"
    exit 0
  fi
  sleep 4
done
