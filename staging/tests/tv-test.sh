#!/bin/sh
# tv-test.sh — observation + app-control harness for the Disney-family stall bisect.
#
# Read/observe + app lifecycle only. It does NOT change blocking state:
#   blocking on/off -> nospy-ctl.sh (Life's Good) / Glasshouse flag (see PLAN in docs)
#
# Usage:
#   tv-test.sh state              blocking state summary (mounts, markers, flags, conf)
#   tv-test.sh fg                 foreground app info
#   tv-test.sh snap <label>       full snapshot -> staging/tests/<ts>-<label>/
#   tv-test.sh launch <appid>     close + relaunch app, show foreground
#   tv-test.sh close <appid>      close app
#   tv-test.sh nuke <appid>       close + kill the app's webprocess(es) (hard reset)
#   tv-test.sh wait <sec>         sleep
#   tv-test.sh shot <name>        screenshot -> staging/tests/shots/<name>.png
#   tv-test.sh console [n]        last n CONSOLE lines from dbg-log (default 300)
#   tv-test.sh netstat            current connections (netstat -an)
#   tv-test.sh ps <appid>         webprocess pids matching appid

KEY=/root/lgtv/staging/keys/lgtv_ed25519
TV=192.168.1.184
OUT=/root/lgtv/staging/tests
SSH_OPTS="-i $KEY -o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new"

tssh() { ssh $SSH_OPTS root@$TV "$@"; }
luna() { tssh "luna-send -n 1 -w ${2:-8000} luna://$1 '${3:-{}}' </dev/null"; }

cmd_state() {
  tssh '
    echo "== uptime =="; uptime
    echo "== /etc/hosts mounts =="; mount | grep " /etc/hosts " || echo "(no mount - stock hosts)"
    echo "== hosts size/lines =="; wc -c /etc/hosts; grep -c . /etc/hosts
    echo "== markers =="
    grep -q "lifesgoodwithoutspying" /etc/hosts && echo "LG marker: YES" || echo "LG marker: no"
    grep -q "LG Ad & Telemetry Blackhole" /etc/hosts && echo "GH marker: YES" || echo "GH marker: no"
    for d in tags.tiqcdn.com su.lge.com us.ibs.lgappstv.com; do
      grep -qE "(^|[[:space:]])$d([[:space:]]|$)" /etc/hosts && echo "blocked: $d" || echo "NOT blocked: $d"
    done
    echo "== flags =="
    printf "adblock_enabled: "; cat /var/lib/tvweb/adblock_enabled 2>/dev/null || echo "(missing = off)"
    printf "hbc_block_updates: "; ls /var/luna/preferences/webosbrew_block_updates >/dev/null 2>&1 && echo "YES" || echo "no"
    echo "== LG conf =="; cat /var/lib/webosbrew/lifesgoodwithoutspying.conf 2>/dev/null || echo "(defaults)"
    echo "== LG ctl status =="
    [ -x /media/developer/apps/usr/palm/applications/ooo.lew.lifesgoodwithoutspying/init/nospy-ctl.sh ] && \
      sh /media/developer/apps/usr/palm/applications/ooo.lew.lifesgoodwithoutspying/init/nospy-ctl.sh status 2>/dev/null | head -25
    echo "== firmware hosts source =="
    ls -la /var/lib/webosbrew/hosts-firmware 2>/dev/null || echo "(absent)"
  '
}

cmd_fg() { luna com.webos.applicationManager/getForegroundAppInfo 5000 '{}'; }

cmd_snap() {
  label="${1:-snap}"
  ts=$(date +%Y%m%d-%H%M%S)
  dir="$OUT/$ts-$label"
  mkdir -p "$dir"
  {
    echo "# snapshot $ts — $label"
    cmd_state
    echo; echo "== foreground =="; cmd_fg
    echo; echo "== /etc/hosts (full) =="; tssh 'cat /etc/hosts'
    echo; echo "== mounts (hosts-ish) =="; tssh 'mount | grep -i hosts'
    echo; echo "== netstat =="; tssh 'netstat -an 2>/dev/null | head -250'
  } > "$dir/snapshot.txt" 2>&1
  tssh 'grep CONSOLE /var/log/dbg-log 2>/dev/null | tail -400' > "$dir/console.log" 2>/dev/null
  echo "snapshot: $dir"
}

cmd_launch() {
  appid="$1"
  [ -n "$appid" ] || { echo "usage: launch <appid>"; exit 2; }
  tssh "luna-send -n 1 -w 5000 luna://com.webos.applicationManager/close '{\"id\":\"$appid\"}' </dev/null" >/dev/null 2>&1
  sleep 2
  tssh "luna-send -n 1 -w 10000 luna://com.webos.applicationManager/launch '{\"id\":\"$appid\"}' </dev/null"
  sleep 3
  echo; echo "foreground:"
  cmd_fg
}

cmd_close() {
  appid="$1"
  [ -n "$appid" ] || { echo "usage: close <appid>"; exit 2; }
  tssh "luna-send -n 1 -w 5000 luna://com.webos.applicationManager/close '{\"id\":\"$appid\"}' </dev/null"
}

cmd_nuke() {
  appid="$1"
  [ -n "$appid" ] || { echo "usage: nuke <appid>"; exit 2; }
  cmd_close "$appid"
  sleep 2
  tssh "for p in /proc/[0-9]*/cmdline; do
      c=\$(tr '\0' ' ' < \"\$p\" 2>/dev/null) || continue
      case \"\$c\" in *\"for p in /proc\"*) continue ;; esac
      case \"\$c\" in *\"$appid\"*)
        pid=\$(echo \"\$p\" | cut -d/ -f3)
        echo \"killing \$pid: \$c\"
        kill -9 \$pid 2>/dev/null
      ;; esac
    done"
}

cmd_shot() {
  name="${1:-shot-$(date +%H%M%S)}"
  mkdir -p "$OUT/shots"
  tssh "luna-send -n 1 -w 8000 luna://com.webos.service.capture/executeOneShot '{\"path\":\"/tmp/tv-test.png\"}' </dev/null" >/dev/null 2>&1
  scp $SSH_OPTS root@$TV:/tmp/tv-test.png "$OUT/shots/$name.png" >/dev/null 2>&1 \
    && echo "shot: $OUT/shots/$name.png" || echo "screenshot failed"
}

cmd_console() { tssh "grep CONSOLE /var/log/dbg-log 2>/dev/null | tail -${1:-300}"; }
cmd_netstat() { tssh 'netstat -an 2>/dev/null'; }
cmd_ps() {
  appid="$1"
  tssh "for p in /proc/[0-9]*/cmdline; do
      c=\$(tr '\0' ' ' < \"\$p\" 2>/dev/null) || continue
      case \"\$c\" in *\"for p in /proc\"*) continue ;; esac
      case \"\$c\" in *\"$appid\"*) echo \"\$(echo \$p | cut -d/ -f3): \$c\" ;; esac
    done"
}

case "$1" in
  state)   cmd_state ;;
  fg)      cmd_fg ;;
  snap)    shift; cmd_snap "$@" ;;
  launch)  shift; cmd_launch "$@" ;;
  close)   shift; cmd_close "$@" ;;
  nuke)    shift; cmd_nuke "$@" ;;
  wait)    sleep "${2:-60}" ;;
  shot)    shift; cmd_shot "$@" ;;
  console) shift; cmd_console "$@" ;;
  netstat) cmd_netstat ;;
  ps)      shift; cmd_ps "$@" ;;
  *) sed -n '2,20p' "$0"; exit 1 ;;
esac
