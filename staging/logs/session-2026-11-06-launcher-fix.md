# Session — 2026-11-06 — Launcher boot-race fix: implemented, deployed, verified

Window: ~30 min TV access granted by operator. Result: **fixed and verified on
two consecutive cold boots.**

## Changes made (all review-hardened)

**Launcher source** (`/root/lgtv/tools/webos-launcher`, v1.0.5 → **1.0.6**):

- `src/lib/luna.ts` — removed the permanent `serviceState` latch entirely.
  Every call now tries the loopback helper first and falls back per call;
  a failed probe is retried on the next call. 501→bridge unchanged.
- `src/app.tsx` — app list now also refetches on `visibilitychange` and
  `webOSRelaunch` (was: retry loop ~18 s then permanent empty); inputs got
  the same `webOSRelaunch` listener alongside their existing
  `visibilitychange` refetch.
- `public/appinfo.json` — version bumped to 1.0.6.

**Boot script** (`tools/tvhome-watcher/launcher-as-home.sh`):

- Before the final home launch, wait (bounded 30 s) for the helper port to be
  LISTENing, probing `/proc/net/tcp` for `0100007F:B235 … 0A` (not a log-line
  grep). On timeout: log, re-run the idempotent helper hook once, short
  re-wait, launch anyway.
- `init.d-launcher-service` — stale `52-` undo comment corrected to `42-`.

## Deploy

- `npm run build && npm run package` → `works.partridge.webos-launcher_1.0.6_all.ipk`
- Installed over SSH via `luna://com.webos.appInstallService/dev/install`
  (first scp attempt dropped mid-transfer; retry clean).
- Pushed `launcher-as-home.sh` + `42-launcher-service` to the TV.
- Two reboots to verify.

## Verification (two consecutive cold boots)

Boot 1 (00:17):

```
launcher-as-home.log:  mounted / restarted sam / helper listening after 0s / launch true
launcher-service.log:  listening 00:17:07.713
                       calls 00:17:09.605–09.772: getPreferences, getAllInputStatus,
                       getAppLoadStatus, apps — all ok=true
messages:              launch 00:17:08.117, visible 00:17:10.112
watcher:               "launcher in front"
```

Boot 2 (00:19) — the interesting one:

```
launcher-as-home.log:  helper listening after 2s
launcher-service.log:  listening 00:19:25.638
                       a few transient ok=false at 00:19:26.5 (system still settling)
                       → SAME calls retried and succeeded 00:19:27.0
                       → full app-list burst ok=true at 00:19:35
foreground:            com.webos.app.home
```

Boot 2 directly demonstrates the fix's resilience: transient call failures
that previously would have latched the page dead were absorbed — the page
retried by itself and completed its data load.

RAM-copy checks: version 1.0.6, `app.js` sha256 `8afbe927…5711` == VM build,
beacon script gone.

## State after session

- Fix live: RAM copy + boot script + installed app all 1.0.6.
- Repo committed: `176b07c` ("Fork: loopback helper client, Homebrew live app
  list, boot-race recovery (v1.0.6)", 8 files, +124/−18) — **not pushed**.
- Not yet done (optional plan C): watcher-side helper liveness check — if the
  helper dies mid-session, home still breaks until a page/app restart.
- `/tmp/index.html.bak` (diagnostic backup) is gone — tmpfs cleared by reboot.

## Remaining follow-ups

1. Push commit `176b07c` to `partridgeworks/webos-launcher` when wanted.
2. Optional: watcher helper-liveness (plan C) if mid-session helper death
   ever observed.
3. Operator to eyeball the TV: home screen with apps on both boots.
