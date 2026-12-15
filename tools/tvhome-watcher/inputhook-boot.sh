#!/bin/sh
# Robust inputhook boot worker (lgtv project, 2026-10-27).
#
# The stock inputhook init.d script starts the service immediately at boot,
# but lginput2/micomservice may still be (re)starting — the injection can land
# on a process that is about to be replaced, leaving the hook dead for that
# boot (seen 2026-10-27). This worker waits until the input processes have had
# the same PID for a few checks, then forces a fresh injection (clears the
# once-per-boot marker, restarts the service) and verifies; one retry.
#
# Installed via /var/lib/webosbrew/init.d/inputhook (which just launches this
# detached). Undo: restore the stock script or remove the init.d file.

LOG=/tmp/inputhook-boot.log
echo "=== inputhook boot worker $(date) ===" >> "$LOG"

# Keep the boot input pointed at the launcher (the TV rewrites this setting as inputs are used).
# The *normal* launcher app id, so webOS opens it early in boot — long before the boot scripts
# (and the home takeover) run. The takeover then switches to the home copy at ~40s.
luna-send -n 1 -w 5000 luna://com.webos.settingsservice/setSystemSettings \
    '{"category":"general","settings":{"lastInputApp":"works.partridge.webos-launcher","physicalLastInputApp":"works.partridge.webos-launcher"}}' >> "$LOG" 2>&1

wait_stable() {
    name="$1"; prev=""; stable=0
    for i in $(seq 1 120); do
        cur="$(pgrep -n "$name" 2>/dev/null)"
        if [ -n "$cur" ] && [ "$cur" = "$prev" ]; then
            stable=$((stable + 1))
            [ "$stable" -ge 3 ] && { echo "$name stable at pid $cur" >> "$LOG"; return 0; }
        else
            stable=0
        fi
        prev="$cur"
        sleep 2
    done
    echo "$name never stabilized" >> "$LOG"
    return 1
}

inject() {
    rm -f /tmp/inputhook
    pkill -f "[o]rg.webosbrew.inputhook.service" 2>/dev/null
    sleep 1
    luna-send -n 1 -w 5000 "luna://org.webosbrew.inputhook.service/start" '{}' >> "$LOG" 2>&1
    sleep 6
}

wait_stable lginput2 && wait_stable micomservice
sleep 3
inject

if ! grep -q "Replacing" /tmp/lginput-hook-lginput2.log 2>/dev/null; then
    echo "first injection attempt did not land; retrying" >> "$LOG"
    inject
fi

if grep -q "Replacing" /tmp/lginput-hook-lginput2.log 2>/dev/null; then
    echo "hook active $(date)" >> "$LOG"
else
    echo "hook FAILED after retry $(date)" >> "$LOG"
fi
