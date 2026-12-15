#!/bin/sh
# Point the TV's boot "last input" at the launcher (fixes cold boot -> HDMI 1).
# Saves the original settings once to /var/lib/webosbrew/tvhome-last-input.orig
# (same pattern as TheBoringTV's as-home.sh). Undo: restore the saved JSON via
#   luna-send -n 1 luna://com.webos.settingsservice/setSystemSettings \
#     '{"category":"general","settings":{"lastInputApp":"<orig>","physicalLastInputApp":"<orig>"}}'
ORIG=/var/lib/webosbrew/tvhome-last-input.orig
[ -f "$ORIG" ] || luna-send -n 1 -w 5000 luna://com.webos.settingsservice/getSystemSettings \
    '{"category":"general","keys":["lastInputApp","physicalLastInputApp","homeAutoLaunch"]}' > "$ORIG" 2>&1
luna-send -n 1 -w 5000 luna://com.webos.settingsservice/setSystemSettings \
    '{"category":"general","settings":{"lastInputApp":"works.partridge.webos-launcher","physicalLastInputApp":"works.partridge.webos-launcher"}}' > /tmp/set-lastinput.json 2>&1
sleep 1
luna-send -n 1 -w 5000 luna://com.webos.settingsservice/getSystemSettings \
    '{"category":"general","keys":["lastInputApp","physicalLastInputApp","homeAutoLaunch"]}' > /tmp/lastinput-now.json 2>&1
echo "orig: $(cat "$ORIG")"
echo "now:  $(cat /tmp/lastinput-now.json)"
echo "set:  $(cat /tmp/set-lastinput.json)"
