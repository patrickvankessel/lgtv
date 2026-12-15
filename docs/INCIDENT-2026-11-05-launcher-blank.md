# INCIDENT — 2026-11-05 — Blank launcher home ("no apps / inputs unavailable")

Status: **RESOLVED — fix implemented, deployed, verified on two consecutive
cold boots (2026-11-06).** Details: `staging/logs/session-2026-11-06-launcher-fix.md`.
Launcher v1.0.6: latch removed from `luna.ts`, refetch on visibility/relaunch,
boot script waits for the helper port before launching. Remaining optional:
watcher-side helper liveness (plan C).

## Resolution (2026-11-06)

- **Fix B applied** — `src/lib/luna.ts` latch + `serviceState` removed
  (per-call helper probe); `src/app.tsx` refetches apps/inputs on
  `visibilitychange`/`webOSRelaunch`; version 1.0.6 built, packaged,
  installed; `app.js` sha256 `8afbe927…5711` verified on the TV.
- **Fix A applied** — `launcher-as-home.sh` waits (≤30 s) for the helper
  port LISTEN state via `/proc/net/tcp`, with timeout logging + one-shot
  helper restart; pushed to the TV.
- **Verified** — two cold boots: helper calls from the page within ~2 s of
  the helper listening, home visible, foreground = home, no intervention.
  Boot 2 included transient `ok=false` calls that the page retried and
  recovered from — the exact failure class that used to be fatal.


## Symptom

After two reboots, the TV's home screen (the custom
`works.partridge.webos-launcher` mounted as `com.webos.app.home`) showed no
apps and error messaging along the lines of "could not read the app list /
inputs" ("inputs/apps are unavailable" per the user).

## Architecture context (built by earlier sessions, Oct 27 – Nov 2)

This TV does NOT run LG's stock home. It runs a RAM home takeover:

- `/var/lib/webosbrew/init.d/42-launcher-service` → starts
  `/var/lib/tvhome-watcher/launcher-service.js`, a root loopback helper on
  `127.0.0.1:45621` that proxies a fixed allowlist of luna calls for the
  launcher page (the page's own luna calls are denied while it runs under the
  `com.webos.app.home` identity).
- `45-launcher-as-home` → copies `works.partridge.webos-launcher` to RAM,
  rewrites its appinfo to `com.webos.app.home`, bind-mounts it over
  `/usr/palm/applications/com.webos.app.home`, restarts `sam`, sleeps 4s,
  launches home.
- `55-tvhome-watcher` → `watcher.js`: HOME-key/boot/wake handling.
- `inputhook` → `org.webosbrew.inputhook` app + `home-press.sh` for the
  remote's HOME key.
- Plus `30-fix-tvmanufacturer` (Disney+/Peacock configd fix) and
  `99-block-update-domains`.

## Root cause: boot race + a non-recovering fallback latch

1. The launcher page fetches data from the loopback helper. Its JS tries
   `fetch('http://127.0.0.1:45621/call')` first; on any network error it sets
   an internal `_e="down"` latch and permanently falls back to
   `window.PalmServiceBridge` — which fails under the takeover id (the exact
   denial mechanism is *unproven*; the fallback empirically fails — see
   "Review findings" below). The latch never retries the fetch for the life
   of the page.
2. At boot the race is lost: SAM launched home at **22:10:34.1**, the helper
   only started listening at **22:10:35.7** (node startup ≈7 s under boot
   load). The page's first fetch hit a closed port → latch down → every later
   call (app list, inputs, prefs) went through the dead fallback → empty
   rows + error toasts.
3. No self-recovery: a plain `launch` of a running webOS app only fires a
   `webOSRelaunch` event — it does not reload the page. The broken page
   instance stayed resident across all subsequent HOME presses and relaunches
   (a reboot re-runs the race; two prior boots' logs are rotated away, so
   "every boot" is inferred, not proven).

## Evidence

- Helper log: `listening … 22:10:35.675` then **zero calls** until manual
  curl tests — the page never reached it.
- `/var/log/messages`: home launch at 22:10:34.124, visible at 22:10:36.288.
- Fresh renderer restart (kill PID 5773 + relaunch) at 22:27 → helper log
  immediately shows `call apps ok=true`, `getPreferences`, `getAllInputStatus`,
  `getAppLoadStatus` — the whole stack works when the page loads after the
  helper is up.

## Current TV state (as of last action, 22:27)

- Launcher renderer was killed and home relaunched → fresh page → helper
  calls flowing → **home should be displaying apps again** (user to confirm).
- A diagnostic beacon script was injected into the RAM copy of
  `/usr/palm/applications/com.webos.app.home/index.html` (tmpfs). It is
  harmless, sends nothing now (its tunnel is down), and **disappears on the
  next reboot** when the mount is rebuilt from source. Backup of the pristine
  file is at `/tmp/index.html.bak` on the TV if early removal is wanted.
- No TV commands sent after the user's stop request.

## Fix plan (refined after independent review — see "Review findings")

### A. Boot-script fix (small, TV-side, recommended first)

In `45-launcher-as-home.sh`, before the final launch, wait for the helper to
be actually listening (bounded ~30 s). **Use a port probe, not a log-line
grep** (a helper that logs then dies would defeat the grep; a probe proves a
listener exists):

```sh
i=0
while [ "$i" -lt 30 ] && ! grep -q "0100007F:B235 00000000:0000 0A" /proc/net/tcp; do
    i=$((i+1)); sleep 1
done
[ "$i" -ge 30 ] && echo "helper not listening after 30s" >> "$LOG"
```

(Hex `0100007F:B235` = 127.0.0.1:45621, state `0A` = LISTEN.) On timeout,
log it, optionally re-run the idempotent helper hook once
(`sh /var/lib/webosbrew/init.d/42-launcher-service`), then launch anyway.
Verify the deployed helper hook is `42-` (before `45-`; the repo comment
mentioning `52-` is stale — do not rename it to 52 or the wait blocks on a
helper that starts after 45).

### B. Launcher-source fix (proper — source found at `tools/webos-launcher`)

In `src/lib/luna.ts`:

- Remove the latch **and the `serviceState` variable entirely** (the
  line-44 short-circuit, the `'down'` write, and the now-dead `'up'` writes).
  Always try the helper first, fall back per call. 501→bridge stays.
- Hung-helper cost: if the helper accepts TCP but never answers, every call
  pays `TIMING.lunaTimeoutMs` (4 s) before fallback — acceptable; refused
  port is ~instant. Do not add a long-TTL negative cache (it would re-break
  boot).
- In `src/app.tsx`: the app-list retry loop (~6 attempts × 3 s ≈ 18 s) is the
  only self-heal for apps — add a refetch on `visibilitychange`/
  `webOSRelaunch`; the inputs row currently refetches only on
  `visibilitychange`, mirror the same treatment.
- Bump `public/appinfo.json` version (1.0.5 → 1.0.6 for traceability — done).

### Deployment caveats

- `npm run install:tv` updates **disk**; the running home is the **RAM copy**
  from boot. Fix B is not live until a reboot (or re-running the takeover +
  killing the home webprocess). Do not mistake the normal-id app instance
  that install.sh launches for verification.
- Takeover localStorage config (`launcher-config-v1`, `launcher-usage-v1`,
  `launcher-icon-cache-v1`) lives under the `com.webos.app.home` identity and
  is untouched by app updates — never uninstall to "refresh" it.
- Push the modified `launcher-as-home.sh` to `/var/lib/tvhome-watcher/` too
  (the stack README's deploy snippet only scp's watcher.js/home-press.sh).
- Optional plan C (watcher/helper liveness): nothing supervises the helper
  after init.d — if it dies mid-session, home breaks even with Fix B. A
  periodic `/proc/net/tcp` check + idempotent restart in `watcher.js` closes
  that hole.

## Review findings (independent, 2026-11-05)

Two fresh-context subagents reviewed this incident + fix plan independently:

**Adversarial review (diagnosis): CONFIRMED** — race timing re-derived from
logs (1.55 s window; note `/var/log/messages` is UTC), latch verified present
in the deployed bundle (sha256 match), relaunch≠reload verified (stable
renderer set, zero calls), recovery verified (kill+launch → calls; beacon
recorded `/local-ok` 200, 297 KB). Caveats recorded: bridge-denial mechanism
unproven (fallback empirically fails; LS2 config consistent but not
decisive); node startup ≈7 s (not 10); "every reboot" inferred; first 22:27
call was the injected beacon, app calls followed.

**Fix review: correct and minimal, with refinements** — port probe over log
grep; delete `serviceState` entirely; add visibilitychange refetch (apps
heal ≤18 s, inputs only on an event); RAM-copy deployment caveat; helper
liveness supervision; version bump; push launcher-as-home.sh on deploy.
Findings folded into the plan above.

## Other observations (not the cause, note for later)

- Load average ~13 with 85% idle CPU; `watcher.js` sits in D-state. Likely
  eMMC/boot-time I/O contention; worth a look but not the failure cause.
- Home goes `visible:false` ~8s after launches — appeared to correlate with
  user key presses (inputhook logs show activity); not investigated further.
- `/var/log/com.webos.app.home_criu_dump.log.tgz` exists (old, Dec 2020
  timestamp); CRIU snapshot of the home app — not implicated.

## If it breaks again before the fix

Recovery without reboot (safe, keeps everything else running):

```sh
ssh root@<tv-ip>
luna-send -n 1 luna://com.webos.applicationManager/running '{}'   # find home's processid
kill -9 <home-pid>
luna-send -n 1 -w 8000 luna://com.webos.applicationManager/launch '{"id":"com.webos.app.home"}'
```

That forces a fresh page load; with the helper already up, it recovers.
