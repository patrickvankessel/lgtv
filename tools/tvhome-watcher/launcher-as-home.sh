#!/bin/sh
# Makes webOS open the launcher wherever it would open LG's home (Home button, Back from apps,
# startup). Adapted from TheBoringTV's as-home.sh (MIT) for works.partridge.webos-launcher.
# Runs early at boot from /var/lib/webosbrew/init.d/45-launcher-as-home. It copies the installed
# launcher into RAM, gives the copy LG home's app id, and bind-mounts it over LG's home folder.
# Nothing on disk is changed: to undo, remove the init.d link and restart the TV.
#
# v3 (2026-12-15): the sam restart is REQUIRED (without it sam keeps the stock home's
# cached native appinfo and relaunches the native home instead of the mounted web
# launcher — verified black-screen failure). What is new vs v2: persistent logs, a
# sam/eim readiness gate before launching, and a conditional launch — home is only
# launched when no user app is in front, so the takeover never yanks a user out of an
# app. (Residual: the sam restart itself still kills apps running at that moment; the
# takeover should eventually run earlier in boot to shrink that window.)
SRC=/media/developer/apps/usr/palm/applications/works.partridge.webos-launcher
DST=/usr/palm/applications/com.webos.app.home
TMP=/tmp/launcher-as-home
LOGDIR=/var/lib/webosbrew/logs
LOG=$LOGDIR/launcher-as-home.log

mkdir -p "$LOGDIR"
ts() { date -u +%H:%M:%S; }
log() { echo "[$(ts)] $*" >>"$LOG"; }

[ -f "$SRC/index.html" ] || { log "launcher not installed, leaving LG home alone"; exit 0; }
grep -q " $DST " /proc/mounts && { log "already mounted"; exit 0; }

rm -rf "$TMP" && mkdir -p "$TMP" && cp -a "$SRC/." "$TMP/" || { log "copy failed"; exit 0; }
HIDE='s/"main": *"index.html",/&\n  "visible": false,/'
sed -i 's/"id": *"works.partridge.webos-launcher"/"id": "com.webos.app.home"/; s/"title": *"Launcher"/"title": "Home"/' "$TMP/appinfo.json"
sed -i "$HIDE" "$TMP/appinfo.json"
grep -q '"com.webos.app.home"' "$TMP/appinfo.json" || { log "appinfo rewrite failed"; exit 0; }
mount --bind "$TMP" "$DST" && log "mounted launcher over $DST" || { log "mount failed"; exit 0; }

# Boot-phase foreground logger (persistent; measures the takeover window).
if [ -f /var/lib/tvhome-watcher/boot-fg.sh ]; then
  setsid nohup /bin/sh /var/lib/tvhome-watcher/boot-fg.sh </dev/null >/dev/null 2>&1 &
fi

# The app manager (sam) read the app list before this ran and still has the stock home's
# native appinfo cached; restart it so it re-reads com.webos.app.home from the mount
# (systemd brings it straight back). This kills any app running at this moment — so
# remember what was in front and restore it as soon as sam answers again.
FG_BEFORE=$(luna-send -n 1 -w 4000 luna://com.webos.applicationManager/getForegroundAppInfo '{}' </dev/null 2>/dev/null | sed -n 's/.*"appId":"\([^"]*\)".*/\1/p')
systemctl restart sam >>"$LOG" 2>&1 && log "restarted sam (fg before: '$FG_BEFORE')" || log "sam restart failed"

# Wait (bounded) for sam to answer, then restore the pre-restart front app right away.
# (Home itself is relaunched by the system after a sam restart; only other apps/inputs
# need us.) This shortens the visible gap vs the old fixed sleep.
sam_up() { luna-send -n 1 -w 2000 luna://com.webos.applicationManager/getForegroundAppInfo '{}' </dev/null 2>/dev/null | grep -q 'returnValue'; }
m=0
while [ "$m" -lt 12 ] && ! sam_up; do m=$((m + 1)); sleep 1; done
log "sam answering after ~${m}s"
case "$FG_BEFORE" in
  ""|"com.webos.app.home"|"com.webos.app.inputcommon") ;;
  *)
    luna-send -n 1 -w 5000 luna://com.webos.applicationManager/launch "{\"id\":\"$FG_BEFORE\"}" >>"$LOG" 2>&1
    log "restored '$FG_BEFORE' early (killed by the restart)" ;;
esac

# Wait for the loopback helper to be listening (boot race; the helper node takes seconds).
helper_listening() { grep -q "0100007F:B235 00000000:0000 0A" /proc/net/tcp 2>/dev/null; }
i=0
while [ "$i" -lt 30 ] && ! helper_listening; do i=$((i + 1)); sleep 1; done
if helper_listening; then
  log "helper listening after ${i}s"
else
  log "helper not listening after 30s; re-running its hook once"
  sh /var/lib/webosbrew/init.d/42-launcher-service >>"$LOG" 2>&1
  j=0
  while [ "$j" -lt 10 ] && ! helper_listening; do j=$((j + 1)); sleep 1; done
  helper_listening && log "helper listening after restart (${j}s)" || log "helper still not listening"
fi

# Wait (bounded) for sam + eim readiness so the launcher's first data load is complete:
# the app list must come back non-trivial and stable, and EIM must answer.
sam_ready() {
  N1=$(luna-send -n 1 -w 4000 luna://com.webos.applicationManager/listLaunchPoints '{}' </dev/null 2>/dev/null | grep -o '"id":' | wc -l)
  [ "$N1" -ge 10 ] || return 1
  sleep 1
  N2=$(luna-send -n 1 -w 4000 luna://com.webos.applicationManager/listLaunchPoints '{}' </dev/null 2>/dev/null | grep -o '"id":' | wc -l)
  [ "$N2" = "$N1" ] || return 1
  luna-send -n 1 -w 4000 luna://com.webos.service.eim/getAllInputStatus '{}' </dev/null 2>/dev/null | grep -q '"returnValue": *true'
}
k=0
while [ "$k" -lt 12 ] && ! sam_ready; do k=$((k + 1)); sleep 1; done
log "sam/eim readiness wait: ~${k}s"

# Launch home only when nothing user-facing is in front. Never yank a user out of an app.
FG=$(luna-send -n 1 -w 4000 luna://com.webos.applicationManager/getForegroundAppInfo '{}' </dev/null 2>/dev/null | sed -n 's/.*"appId":"\([^"]*\)".*/\1/p')
case "$FG" in
  ""|"com.webos.app.inputcommon")
    luna-send -n 1 -w 5000 luna://com.webos.applicationManager/launch '{"id":"com.webos.app.home"}' >>"$LOG" 2>&1
    log "launched home (fg='$FG')" ;;
  "com.webos.app.home")
    log "home already in front; no launch" ;;
  *)
    log "user app in front ($FG); not launching home" ;;
esac

# If a user app was in front when the restart hit, it was killed by the restart —
# bring it back unless it (or home) is already in front again.
case "$FG_BEFORE" in
  ""|"com.webos.app.home"|"com.webos.app.inputcommon") ;;
  *)
    FG_NOW=$(luna-send -n 1 -w 4000 luna://com.webos.applicationManager/getForegroundAppInfo '{}' </dev/null 2>/dev/null | sed -n 's/.*"appId":"\([^"]*\)".*/\1/p')
    if [ "$FG_NOW" != "$FG_BEFORE" ]; then
      luna-send -n 1 -w 5000 luna://com.webos.applicationManager/launch "{\"id\":\"$FG_BEFORE\"}" >>"$LOG" 2>&1
      log "relaunched '$FG_BEFORE' (was in front before the sam restart)"
    else
      log "'$FG_BEFORE' already back in front; no relaunch"
    fi ;;
esac
exit 0
