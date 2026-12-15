#!/bin/sh
# Makes webOS open the launcher wherever it would open LG's home (Home button, Back from apps,
# startup). Adapted from TheBoringTV's as-home.sh (MIT) for works.partridge.webos-launcher.
# Runs early at boot from /var/lib/webosbrew/init.d/45-launcher-as-home. It copies the installed
# launcher into RAM, gives the copy LG home's app id, and bind-mounts it over LG's home folder.
# Nothing on disk is changed: to undo, remove the init.d link and restart the TV.
SRC=/media/developer/apps/usr/palm/applications/works.partridge.webos-launcher
DST=/usr/palm/applications/com.webos.app.home
TMP=/tmp/launcher-as-home
LOG=/tmp/launcher-as-home.log

[ -f "$SRC/index.html" ] || { echo "launcher not installed, leaving LG home alone" >"$LOG"; exit 0; }
grep -q " $DST " /proc/mounts && { echo "already mounted" >"$LOG"; exit 0; }

rm -rf "$TMP" && mkdir -p "$TMP" && cp -a "$SRC/." "$TMP/" || exit 0
HIDE='s/"main": *"index.html",/&\n  "visible": false,/'
sed -i 's/"id": *"works.partridge.webos-launcher"/"id": "com.webos.app.home"/; s/"title": *"Launcher"/"title": "Home"/' "$TMP/appinfo.json"
sed -i "$HIDE" "$TMP/appinfo.json"
grep -q '"com.webos.app.home"' "$TMP/appinfo.json" || { echo "appinfo rewrite failed" >"$LOG"; exit 0; }
mount --bind "$TMP" "$DST" && echo "mounted launcher over $DST" >"$LOG" || exit 0

# The app manager (sam) read the app list before this ran and still thinks home is LG's app.
# Restart it so it re-reads com.webos.app.home from the mount (systemd brings it straight back).
systemctl restart sam >>"$LOG" 2>&1 && echo "restarted sam" >>"$LOG"

# Open the home app at boot so the input screen doesn't linger. A short settle after the
# sam restart (launching into a half-restarted app manager is tolerated now: the launcher
# retries its startup calls while empty). The watcher's boot loop retries as backup.
sleep 4

# Wait for the loopback helper to actually be listening before opening home: the page's
# first data call must not hit a closed port (boot race — the helper node process takes
# several seconds to start). Probe the LISTEN state in /proc/net/tcp
# (0100007F:B235 = 127.0.0.1:45621, state 0A). Bounded so a broken helper can't stall boot.
helper_listening() {
  grep -q "0100007F:B235 00000000:0000 0A" /proc/net/tcp 2>/dev/null
}
i=0
while [ "$i" -lt 30 ] && ! helper_listening; do
  i=$((i + 1)); sleep 1
done
if helper_listening; then
  echo "helper listening after ${i}s" >>"$LOG"
else
  echo "helper not listening after 30s; re-running its hook once" >>"$LOG"
  sh /var/lib/webosbrew/init.d/42-launcher-service >>"$LOG" 2>&1
  j=0
  while [ "$j" -lt 10 ] && ! helper_listening; do
    j=$((j + 1)); sleep 1
  done
  helper_listening && echo "helper listening after restart (${j}s)" >>"$LOG" \
    || echo "helper still not listening; launching anyway" >>"$LOG"
fi

luna-send -n 1 -w 5000 luna://com.webos.applicationManager/launch '{"id":"com.webos.app.home"}' >>"$LOG" 2>&1
exit 0
