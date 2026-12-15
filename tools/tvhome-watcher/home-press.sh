#!/bin/sh
# HOME key handler (lginputhook exec action): open the launcher unless it is already in front.
# LG's screensaver is a power state, not a foreground app, and the hook swallows HOME — so a
# HOME press during the screensaver must dismiss it explicitly (turnOnScreen) before the
# usual foreground check. Under the RAM home takeover the launcher runs as com.webos.app.home.
# Deployed on the TV at /var/lib/tvhome-watcher/home-press.sh
# Bound via /home/root/.config/lginputhook/keybinds.json:
#   {"773": {"action": "exec", "command": "sh /var/lib/tvhome-watcher/home-press.sh"}}
PW=$(luna-send -n 1 luna://com.webos.service.tvpower/power/getPowerState "{}" 2>/dev/null)
case "$PW" in
  *"Screen Saver"*) luna-send -n 1 luna://com.webos.service.tvpower/power/turnOnScreen "{}" >/dev/null 2>&1 ;;
esac
FG=$(luna-send -n 1 luna://com.webos.applicationManager/getForegroundAppInfo "{}" 2>/dev/null)
case "$FG" in
  *"\"appId\":\"works.partridge.webos-launcher\""*|*"\"appId\":\"com.webos.app.home\""*) exit 0 ;;
esac
TARGET=works.partridge.webos-launcher
grep -q " /usr/palm/applications/com.webos.app.home " /proc/mounts && TARGET=com.webos.app.home
luna-send -n 1 luna://com.webos.applicationManager/launch "{\"id\":\"$TARGET\"}" >/dev/null 2>&1
