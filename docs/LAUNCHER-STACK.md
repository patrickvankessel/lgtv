# LAUNCHER STACK — custom home screen (works.partridge.webos-launcher)

Everything about the custom launcher that replaced LG's home on this TV.
Discovered/documented 2026-11-05 during the blank-home incident
(`docs/INCIDENT-2026-11-05-launcher-blank.md`).

## Source code

| | |
|---|---|
| Location | **`/root/lgtv/tools/webos-launcher`** (this VM) |
| Remote | **origin** https://github.com/patrickvankessel/webos-launcher (our fork mirror) · **upstream** https://github.com/partridgeworks/webos-launcher (reference only — never push) |
| Basis | Upstream `partridgeworks/webos-launcher` v1.0.0 + local fork work |
| Deployed version | **1.0.6** (`public/appinfo.json`) |
| Proof of match | `dist/assets/app.js` sha256 == TV's installed + RAM-copy `app.js` sha256 (`8afbe927…5711`) |
| Repo state | All fork work committed and pushed (`176b07c`, pushed 2026-12-15). Project container: `patrickvankessel/lgtv` (this fork = submodule) |

## TV-side components (installed Oct 27 – Nov 2)

| Component | Path | Role |
|---|---|---|
| Launcher app | `/media/developer/apps/usr/palm/applications/works.partridge.webos-launcher` | the app (built) |
| Home takeover | `init.d/45-launcher-as-home` → `/var/lib/tvhome-watcher/launcher-as-home.sh` | copies app to RAM, rewrites id → `com.webos.app.home`, bind-mounts over LG home, restarts `sam`, launches |
| Loopback helper | `init.d/42-launcher-service` → `/var/lib/tvhome-watcher/launcher-service.js` | root helper on `127.0.0.1:45621`, allowlisted luna proxy + `launcher://apps` (reads icons as root); 501 for unknown URIs |
| Watcher | `init.d/55-tvhome-watcher` → `/var/lib/tvhome-watcher/watcher.js` | HOME key / boot / wake handling; launches home when LG home appears |
| Input hook | `init.d/inputhook` + `org.webosbrew.inputhook` app | HOME key → `home-press.sh`; `set-boot-input.sh` fixes cold-boot input |
| TVManufacturer fix | `init.d/30-fix-tvmanufacturer` | re-applies `tv.model.TVManufacturer` (Disney+/Peacock hang without it) |
| Update blocking | `init.d/99-block-update-domains` | hosts-blocking of LG update domains |

Data flow: launcher page → `fetch http://127.0.0.1:45621/call` → helper →
`luna-send` as root. Fallback path (page's own `PalmServiceBridge`) is
**denied** while the page runs under the `com.webos.app.home` takeover id —
which is why the helper exists.

## Build & deploy

```sh
cd /root/lgtv/tools/webos-launcher
npm install
npm run build          # tsc + vite → dist/
npm run package        # dist/ → build/*.ipk
cp tv.env.example tv.env   # set TV_HOST=root@192.168.1.184 (git-ignored)
npm run install:tv     # scp IPK + luna install + launch (keeps localStorage)
```

Deployed IPK history kept on the TV: `/media/developer/tmp/works.partridge.webos-launcher_1.0.{1..5}_all.ipk`.

## Known bug — FIXED (v1.0.6, 2026-11-06) and verified

**Boot race + permanent fallback latch.** Full analysis:
`docs/INCIDENT-2026-11-05-launcher-blank.md`. What happened and what was done:

1. **Bug:** `src/lib/luna.ts` latched `serviceState='down'` on the first
   network error and never re-probed → a page loading before the helper
   listens (~1.5 s boot window) was broken until its process restarted. The
   fallback's failure under the takeover id is empirical; the exact denial
   mechanism is unproven.
2. **Fix applied (source, v1.0.6):** the latch **and `serviceState` deleted** —
   every call tries the helper first, falls back per call (refused loopback ≈
   instant; a hung helper costs 4 s/call). `src/app.tsx` refetches apps +
   inputs on `visibilitychange`/`webOSRelaunch`.
3. **Fix applied (boot script):** `launcher-as-home.sh` waits (bounded 30 s)
   for the helper port to LISTEN — `/proc/net/tcp` probe
   (`0100007F:B235 … 0A`), timeout logging, one-shot idempotent helper
   restart, launch anyway. Hook stays `42-` (before `45-`).
4. **Verified:** two consecutive cold boots — page calls within ~2 s of the
   helper listening, home visible, no intervention; boot 2 included transient
   `ok=false` calls the page recovered from by itself. Session record:
   `staging/logs/session-2026-11-06-launcher-fix.md`.
5. **Still open (optional, plan C):** watcher-side helper liveness check +
   restart — nothing supervises the helper after init.d; if it dies
   mid-session, home still breaks until the app/page restarts.

## Manual recovery (no reboot)

```sh
ssh root@192.168.1.184
luna-send -n 1 luna://com.webos.applicationManager/running '{}'   # home's processid
kill -9 <home-pid>
luna-send -n 1 -w 8000 luna://com.webos.applicationManager/launch '{"id":"com.webos.app.home"}'
```

## Notes

- The launcher app also exists upstream as a **root-free** app
  ("No root required" per its GitHub description) — the root here is only for
  the home takeover + helper.
- The 2026-11-05 diagnostic beacon script lived only in the TV's RAM copy of
  `index.html`; it was removed by the 2026-11-06 reboots (RAM copy rebuilt
  from the updated source).
