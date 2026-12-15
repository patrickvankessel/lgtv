#!/bin/sh
# webosbrew boot hook: start the TV Home watcher (HOME key -> webos-launcher).
# Installed at /var/lib/webosbrew/init.d/55-tvhome-watcher.
# Undo: rm /var/lib/webosbrew/init.d/55-tvhome-watcher; kill "$(cat /tmp/tvhome-watcher.pid)"; reboot.
[ -f /var/lib/tvhome-watcher/watcher.js ] || exit 0
if [ -f /tmp/tvhome-watcher.pid ] && kill -0 "$(cat /tmp/tvhome-watcher.pid)" 2>/dev/null; then
  exit 0
fi
setsid nohup /usr/bin/node /var/lib/tvhome-watcher/watcher.js </dev/null >/tmp/tvhome-watcher.out 2>&1 &
exit 0
