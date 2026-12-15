# TV Home stack (launcher + HOME hijack + takeover)

The deployed "home screen" stack on the rooted C1 (2026-10-27):

| Layer | What | Where |
|---|---|---|
| **webos-launcher** (fork of partridgeworks; deployed **v1.0.6**, source at `/root/lgtv/tools/webos-launcher`) | The launcher UI (minimalist black: clock, apps row, inputs, LG Store tile). Fork adds: order-by-most-used, Homebrew live app list, store unhidden + catalog entry, service-menu tile | `/media/developer/apps/.../works.partridge.webos-launcher` |
| **loopback helper** (`launcher-service.js`, init.d hook `42-launcher-service`) | Root helper on `127.0.0.1:45621`; allowlisted luna proxy + `launcher://apps` (reads icons as root). The page's own luna calls are denied under the takeover id, so it fetches here first, with the direct bridge as fallback | `/var/lib/tvhome-watcher/launcher-service.js` |
| **RAM home takeover** (`launcher-as-home.sh`) | Copies the launcher into RAM with LG home's app id and bind-mounts it over LG's home folder at boot, restarts `sam`. The system itself then opens the launcher on HOME / Back-from-app — **no injection window** | hook `45-launcher-as-home` |
| **lginputhook** (Simon34545 v1.5.1) | HOME key → runs `home-press.sh`; swallows the key. Mainly covers native apps (Netflix) that don't hand HOME to the system | keybind in `/home/root/.config/lginputhook/keybinds.json` |
| **tvhome-watcher** (`watcher.js`) | Boot loop (brings the launcher forward until it's actually in front) + LG-home fallback; resolves which id is "home" from `/proc/mounts` | init.d hook `55-tvhome-watcher` |
| **inputhook boot worker** (`inputhook-boot.sh`) | Waits for stable input PIDs, re-sets `lastInputApp`, forces a fresh injection, retries once | replaces the app's stock init.d script |
| **TVManufacturer fix** (`init.d-fix-tvmanufacturer`) | Restores the missing `tv.model.TVManufacturer` config at boot (RAM-only fix; required by the updated Disney+/Peacock apps — without it they hang on loading) | hook `30-fix-tvmanufacturer` |

## Deploy

```sh
KEY=/root/lgtv/staging/keys/lgtv_ed25519
TV=192.168.1.184

# watcher
ssh -i $KEY root@$TV 'mkdir -p /var/lib/tvhome-watcher'
scp -i $KEY watcher.js home-press.sh root@$TV:/var/lib/tvhome-watcher/
scp -i $KEY autostart.sh root@$TV:/var/lib/webosbrew/init.d/55-tvhome-watcher
ssh -i $KEY root@$TV 'chmod +x /var/lib/webosbrew/init.d/55-tvhome-watcher /var/lib/tvhome-watcher/home-press.sh && sh /var/lib/webosbrew/init.d/55-tvhome-watcher'

# HOME binding (lginputhook must be installed + launched once)
ssh -i $KEY root@$TV 'printf "%s" "{\"773\": {\"action\": \"exec\", \"command\": \"sh /var/lib/tvhome-watcher/home-press.sh\"}}" > /home/root/.config/lginputhook/keybinds.json'
```

lginputhook IPK: v1.5.1, sha256 `604d556a932ec60cee1f041b144aa03d3b49043212568d4cc5bd5854c7ac88ec`
(matches the HBC catalog). Install like any IPK over SSH (`luna://com.webos.appInstallService/dev/install`)
and launch it once — that triggers the injection and writes `/var/lib/webosbrew/init.d/inputhook`.

## How it behaves

- HOME → **system opens the launcher natively** (it *is* `com.webos.app.home` under the
  takeover) — works from the first second of boot. The inputhook (once injected ~26s in)
  additionally swallows HOME for native apps like Netflix that don't hand it to the system.
- Back-from-app → launcher (system-level, native).
- Boot → takeover launches the launcher; the watcher's boot loop re-covers if the
  input screen reasserts. Brief input-screen flash possible before boot scripts run.
- LG home is **inaccessible while the takeover is active** (its folder is shadowed).
  The store lives in the launcher: "LG Store" tile in the More row + the app list.
- LG Home config/storage: the home copy runs as a different app id, so its launcher
  config (app list, order, sort mode, usage counts) starts fresh — set up once.
- If the hook ever fails, HOME reaches `/dev/input` and the watcher's LG-home fallback
  covers it (input devices are re-scanned every 30s — early boot may miss some).

## Takeover post-mortem (tried 2026-10-27, reverted same evening)

The RAM takeover (`45-launcher-as-home`) was deployed, then removed after it proved
unstable on webOS 6.5.3. What happened:

- Boot window did NOT close: the takeover runs from init.d like everything else
  (~35-40s into boot), so early HOME presses still hit stock LG home until `sam`
  finishes restarting with the mount in place.
- The home copy's app list never loaded. Prime suspect: luna permissions under the
  `com.webos.app.home` app id differ from a normal dev app's — exactly why TheBoringTV
  routes all its privileged calls through a registered *service* instead of calling
  luna from the page. A startup race (the takeover launches the app right after the
  `sam` restart) compounds it, and the launcher has no retry on the initial app-list
  load.
- After a relaunch the home copy entered a bad state: the system believed home was
  open while nothing rendered, so HOME (system and inputhook both) kept targeting a
  dead app — HOME/BACK appeared dead and the input UI was hard to escape.

Reverted with `rm /var/lib/webosbrew/init.d/45-launcher-as-home` + reboot — verified
clean (mount gone, LG home restored, watcher/hook stack working). The undo path works.

**A proper takeover for this launcher = a bigger project**: add a registered webOS
service to the launcher package (TheBoringTV-style) and route app-list/launch/eim calls
through it, plus a foreground-reload retry in the page. Do it deliberately, not as a
quick patch.

### Follow-up (2026-11-05): takeover re-deployed with a helper — and the predicted race materialized

The takeover is **active again** (launcher v1.0.6 + `launcher-service.js` loopback
helper, hooks 42/45). The post-mortem's "startup race + no retry" prediction came
true: on 2026-11-05 the launcher booted to an empty home ("no apps / could not read
the inputs"). Root cause: `src/lib/luna.ts` latched `serviceState='down'` on the
first network error and never re-probed — the page loads ~1.5 s before the helper
starts listening, the latch trips, and the fallback bridge fails under the
takeover id. Relaunches don't reload the page, so it stayed broken until the
process was restarted.

**Fixed and verified 2026-11-06 (launcher v1.0.6):** latch removed (per-call
helper probe), apps/inputs refetch on `visibilitychange`/`webOSRelaunch`,
`launcher-as-home.sh` now waits (≤30 s, `/proc/net/tcp` LISTEN probe) for the
helper before launching home. Two consecutive cold boots verified — including a
boot with transient call failures that the page recovered from on its own.
Details: `/root/lgtv/staging/logs/session-2026-11-06-launcher-fix.md`.
Remaining optional: watcher-side helper liveness check.

## Undo (any layer, all safe)

```sh
# remove the RAM takeover (LG home returns on reboot):
ssh -i $KEY root@$TV 'rm /var/lib/webosbrew/init.d/45-launcher-as-home; reboot'

# disable the HOME hijack (keep the launcher as a normal app):
ssh -i $KEY root@$TV 'rm -f /var/lib/webosbrew/init.d/inputhook; rm -f /home/root/.config/lginputhook/keybinds.json; reboot'
# or fully remove lginputhook: uninstall org.webosbrew.inputhook (HBC), then reboot.

# remove the watcher:
ssh -i $KEY root@$TV 'rm /var/lib/webosbrew/init.d/55-tvhome-watcher; kill "$(cat /tmp/tvhome-watcher.pid)"; reboot'

# remove the TVManufacturer fix (Disney+/Peacock will hang again on next boot):
ssh -i $KEY root@$TV 'rm /var/lib/webosbrew/init.d/30-fix-tvmanufacturer'

# restore the boot input (original saved at /var/lib/webosbrew/tvhome-last-input.orig):
ssh -i $KEY root@$TV "luna-send -n 1 luna://com.webos.settingsservice/setSystemSettings \
  '{\"category\":\"general\",\"settings\":{\"lastInputApp\":\"com.webos.app.hdmi1\",\"physicalLastInputApp\":\"com.webos.app.hdmi1\"}}'"

# remove the launcher itself: uninstall works.partridge.webos-launcher (HBC) — nothing system-level remains.
```

The takeover is RAM-only (bind mount + sam restart — nothing on disk). The input hook is
memory-only (ezinject): a reboot with the init.d hooks removed is a complete reset.
Keybinds live in one JSON file.

## Files

- `init.d-99-block-update-domains` — boot hook keeping the 6 LG firmware-update domains
  blocked (verify-all-6 + top-up, with a re-check worker for the Glasshouse-mount race;
  deployed at `/var/lib/webosbrew/init.d/99-block-update-domains`; logs to
  `/var/lib/webosbrew/update-domains.log`). Boot-verified 2026-11-03.
- `watcher.js` — vendored from theboringhumane/theboringtv-lgwebos `service/service.js`
  (MIT; itself adapted from zzeppieri/webos-custom-home, MIT), trimmed + foreground-aware
  HOME cycle + boot loop + input-device re-scan.
- `home-press.sh` — the hook's HOME handler (foreground check + launch).
- `autostart.sh` — init.d boot hook for the watcher.
- `launcher-service.js` — the loopback helper: root HTTP service on
  `127.0.0.1:45621` proxying an allowlisted set of luna calls plus
  `launcher://apps` (launch points with icons read as root; 501 for anything
  else). The launcher page fetches here first because its own luna calls fail
  under the takeover id. Deployed at `/var/lib/tvhome-watcher/launcher-service.js`.
- `init.d-launcher-service` — boot hook starting the helper; keep the `42-`
  prefix so it runs **before** `45-launcher-as-home` (the takeover waits for
  the helper's LISTEN state before launching home).
- `launcher-as-home.sh` + `init.d-launcher-as-home` — the RAM home takeover
  (bind-mounts the launcher over LG's home folder at boot; deployed as
  `/var/lib/tvhome-watcher/launcher-as-home.sh` + `/var/lib/webosbrew/init.d/45-launcher-as-home`).
  Since v1.0.6 it also waits (≤30 s, `/proc/net/tcp` LISTEN probe) for the
  helper before launching home.
- `inputhook-boot.sh` — robust inputhook boot worker (stability wait, re-set
  `lastInputApp`, forced fresh injection, retry). Deployed at
  `/var/lib/tvhome-watcher/inputhook-boot.sh`.
- `init.d-inputhook` — replaces the inputhook app's stock init.d script; just launches
  the worker detached. Deployed at `/var/lib/webosbrew/init.d/inputhook`.
- `set-boot-input.sh` — one-shot helper to point the boot input at the launcher
  (superseded by the worker, kept for reference; run interactively — luna-send
  output needs a TTY).
