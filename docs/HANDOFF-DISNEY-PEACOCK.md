# HANDOFF — Disney+ / Peacock stuck (investigation) — **SOLVED FOR GOOD (2026-10-28)**

**Date:** 2026-10-27 → 2026-10-28 · **Status: both apps verified working with blocklists ON.**

## Final root causes (TWO independent breakages)

1. **Missing config** — Disney+ v24.5.8 / Peacock v7.4.302 (updated 2026-10-27) require
   `tv.model.TVManufacturer` in their Device-layer init; this TV's configd composition
   lacks it → device layer never initializes → hang on loading.
   **Fix:** boot hook `/var/lib/webosbrew/init.d/30-fix-tvmanufacturer` (source:
   `tools/tvhome-watcher/init.d-fix-tvmanufacturer`) re-applies it each boot
   (setConfigs is RAM-only). Verified across reboots.
2. **Blocked Tealium domain** — `tags.tiqcdn.com` (Disney+ loads its Tealium tag manager
   during boot; blocked → app stalls). It was blocked via Life's Good's
   `blocklist.d/80-lgchannels.txt` (LG Channels category).
   **Fix:** line commented in `80-lgchannels.txt` + re-applied via `nospy-apply.sh` —
   persistent across reboots (file edit on disk).

**Verified 2026-10-28 ~11:20:** with blocklists fully ON (495 block entries + stubs +
update blocks) and ONLY `tags.tiqcdn.com` unblocked: **Disney+ → full home screen;
Peacock → "Who's watching?" profile screen.** Both confirmed via screenshot capture.

## Caveat (same family as the lgrecommends/store fix)

A **Life's Good app update restores the stock blocklist** → re-comment
`tags.tiqcdn.com` in `80-lgchannels.txt` and re-run `nospy-apply.sh`
(see `docs/OFFICIAL-APPS.md`).

## Observation tooling (reusable!)

- **Screenshots from the TV shell:** `luna-send -n 1 -w 8000
  luna://com.webos.service.capture/executeOneShot '{"path":"/tmp/x.png"}' </dev/null`
  → 960x540 JPEG. (`captureservice` = `com.webos.service.capture`.)
- **Luna traffic monitor:** `ls-monitor` (compact `-c`, JSON `-j`, introspection `-i <svc>`).
- **App console:** `grep CONSOLE /var/log/dbg-log` (renderer console incl. errors, tagged
  with source file/line).
- **App JS is public:** chunks under `cd-dmgz.bamgrid.com/bbd/prod/26.19.1.mrtoad.04/...`
  are fetchable from any machine (403 on nonexistent paths, 200 on real ones).
- **Renderer memory dump** (strings of `/proc/<pid>/maps` rw-p regions) reveals URLs,
  API responses, tokens, RUM payloads — used to see `me`/`switchProfile` results.
- Busybox gotchas: `netstat -an` (needs `-n`; no `-p`); `ps w` unreliable — scan
  `/proc/*/cmdline`; `luna-send` needs `-tt` (interactive) or `-w`+`</dev/null`
  (otherwise silently no-ops).

## Notes

- First boot after a reboot takes several minutes (splash → bokeh loader → home).
  Be patient before declaring it broken; second launches are faster.
  **HBO Max (com.wbd.stream, v7.8.0 — NOT part of the update batch) behaves the same:
  ~7 min from launch to home screen on this TV. Verified working 2026-10-28; no fix
  needed.**
- Disney+ package ships without its `webOSTVjs-1.1.0/` folder (shell's sample-code
  call fails → `webOS is not defined` console line) — harmless; app loads its own
  bridge. Packaging quirk for LG/Disney; no action needed.

## 2026-10-31 incident — "nothing works / empty app list / Disney hung" (diagnosed; mitigations pending)

Two independent failures, neither caused by Glasshouse/Life's Good updates (verified: no
updates happened — all files pre-Oct-28, no app dirs modified since; the family's reboots
+ time did it):

**A. Empty app list + "Homebrew Channel not available" + launch failures = launcher-service
startup race + sticky fallback.** The launcher page (takeover copy) loads at boot; if its
first HTTP fetch to the launcher-service (`http://127.0.0.1:45621/call`) fails (service
not yet bound / boot-order race), the page sets a **sticky "service down" flag** and
permanently falls back to direct luna calls — which are **denied** under the takeover's
`com.webos.app.home` id → empty list + HBC toast + every launch fails.
Proof: service log showed **zero calls since boot** (service was healthy — manual curl
worked); killing the launcher renderer (page reload) fixed everything instantly (calls
arrived, list loaded, launches worked). **Recovery drill: `kill <home webprocess>` — the
system reloads home.**

**B. Disney+ / ESPN hang — CORRECTED (2026-11-01):** the earlier "stale session" call was
**wrong — retracted.** The "no `me` response / no profile data" evidence was collected from
apps that were **suspended** (the TV was displaying the PS5/HDMI input; webOS pauses
non-displayed web apps mid-boot). A suspended app's memory shows a mid-boot state — not a
failure. **User-verified reality: after the full unblock (Nov 1 morning), Disney worked
fine.** Observed pattern that stands: **blocks ON → stall (with the old device-layer
console errors); full unblock → works.** So the remaining real problem is *some blocked
domain in the effective lists* (which list/domain still unidentified — see bisect below).
**Lesson: never diagnose app state from a suspended (non-displayed) app — check
`getForegroundAppInfo` / power state first.**

**NOT the blocklists (for the launcher incident) — corrected:** the effective list flipped
(Glasshouse's list on top since the post-Oct-28 boots), and the delta vs Life's Good's list
is 52 LG subdomain/update/ad domains (nothing Disney-visible) — but given the above, the
**blocklist bisect below is back on the table for the Disney-family stalls.**

**Evening update (Oct 31):** ESPN (`com.espn.espnplus-prod`) stalls the same way —
memory check: no `me` response, no profile data (same stale-session pattern; it even
reaches its ad-player UI but never the content). Full unblock was applied again for the
night (all hosts sinks + stubs unmounted; apps other than the Disney-family ones work).
**Disney/ESPN will remain stuck until their session data is cleared + re-logged-in —
that survives reboots (session is on disk).**

### Mitigations to implement (when TV available)

**SYSTEMIC pattern (Nov 1):** after every reboot (blocks on) a streaming app stalls —
Disney, Peacock (Oct 27), Disney/ESPN (Oct 31), **HBO Max (Nov 1)** — different vendors,
so the culprit is likely a **shared dependency being blocked**. Prime candidates to test
first tomorrow:
- **Update-check domains** (`su.lge.com`, `snu.lge.com`, `su-dev`, `su-ssl` — blocked by
  the 90-updates list + Glasshouse's list + 99-block-update-domains). Apps have
  `checkUpdateOnLaunch: true` — if the launch-time update check hits a blocked domain and
  hangs → stall. (Note: we must NOT unblock real firmware-update domains permanently —
  test with a temp unblock to identify, then find a safer mitigation.)
- `us.ibs.lgappstv.com` / `ibs.lgappstv.com` (LG app-platform; blocked in BOTH lists).
- `lgsmartad.com` / `smartclip*` / `yumenetworks.com` (blocked in both lists — apps' ad
  SDKs may block boot on them).
**Method:** during a stall, grep the app's console for failed fetches (`net::ERR_`,
`Failed to load resource`) + watch `ls-monitor` for a luna call that never returns +
check `netstat` for attempted connections to blocked hosts. Then bisect with temp
unblocks (remember: reboot restores blocks; `nospy-apply.sh` re-applies after edits).

1. **Launcher (empty app list):** patch the fork's `j()` in `tools/webos-launcher/src`
   to **re-probe the service** instead of a sticky-down flag (retry the HTTP fetch every
   ~15 s / on visibilitychange; fall back per-call only). Rebuild + redeploy; also start
   the service earlier / have the takeover wait for its port. Interim drill: kill the
   home renderer (page reload).
2. **Disney-family stalls (Disney/ESPN):** blocks ON → stall; full unblock → works
   (user-verified). **Bisect:** reboot (blocks restored) → fix mount order so Life's
   Good's list is effective → test Disney → if still stalling, unblock candidates one at
   a time in `blocklist.d` (tiqcdn is already unblocked; check what else the app's boot
   needs). *Do not* diagnose from suspended apps (see corrected note above).
3. **Blocklist mount order:** make it deterministic — e.g., rename `50-tvweb` to
   `48-tvweb` so Life's Good's sink (50-) mounts **last/on top**; or merge Glasshouse's
   extra domains into Life's Good's list and disable its mount; add a boot-time check
   (effective list contains expected markers: tiqcdn unblocked, update domains blocked).
4. Optional: health-check script verifying (a) launcher-service reachable, (b) effective
   blocklist markers, (c) config present — run manually after reboots.

### Nov 1 night — passive log findings (read-only)

- **Tonight's Max "stall" was NOT a stall:** its log trail shows a healthy boot **with
  blocks ON** — splash video pipeline running, Widevine EME requests **succeeded**,
  configs OK, remote page loaded + navigated to a show deeplink — then the family backed
  out to HOME ~27 s after launch → **the app was suspended mid-boot** (`keep_alive:false`).
  A suspended web app's boot is PAUSED (JS + network frozen) → "won't load". No errors,
  no failed fetches, no blocked-domain activity.
- **Reinforced lesson: backgrounding pauses boots.** Switching to the launcher / HDMI /
  PS5 / screensaver freezes an app mid-boot; coming back shows the same loading screen.
  Most "stall" reports are likely this + genuinely slow boots (Disney showed ≥8 min of
  visible loading on Oct 27).
- **Load average ~13–16 is NORMAL for this TV** — it's kernel threads in D-state
  (msleep/regulator/tuner, webOS quirk), not CPU (88% idle) and not our stack.
- **Memory tight but not thrashing:** ~45–90 MB free, ~250 MB swap used, swap I/O near
  idle; DNS fast; no storage D-states from user processes.
- **Open:** Oct 31's blocks-ON Disney stall *was* real (foreground device-layer console
  errors) — so blocks can still matter; the bisect stands. But tonight's data says not
  every "stall" is a block issue.
- **Log retention is ~hours** (2 generations) — capture logs during tomorrow's tests.
- **Mitigation candidate to test tomorrow:** set `enableBackgroundRun: true` in the
  affected apps' `appinfo.json` (plaintext + writable) so boots continue while
  backgrounded. Revert = restore the file (backup first).

## 2026-11-02 evening — PERSISTENT UNBLOCK (blocking disabled for now)

Per operator request ("everything unblocked the next time we reboot"), blocking is now
disabled at the source — **a reboot no longer restores it**:

- **Life's Good boot apply disabled:** moved
  `/var/lib/webosbrew/init.d/50-lifesgoodwithoutspying` → `/var/lib/webosbrew/disabled/`.
  → no ad/telemetry hosts sink, no daemon stubs at boot.
  **Undo:** move it back + reboot.
- **Glasshouse adblock disabled:** deleted `/var/lib/tvweb/adblock_enabled`
  (empty/missing = 'off' per `privacy.js`). **Undo:** `echo ads > /var/lib/tvweb/adblock_enabled`
  (or the dashboard toggle) + reboot.
- **Kept:** `30-fix-tvmanufacturer` (config fix), `42-launcher-service`, `45-launcher-as-home`,
  `50-tvweb`, `55-tvhome-watcher`, `inputhook`, `20-tvweb-services`, and
  `99-block-update-domains` (firmware block script).
- **Firmware-update domains: PROTECTED (fixed same evening).**
  `99-block-update-domains` was converted from appends to a **bind-mount**: it generates
  `/var/lib/webosbrew/hosts-firmware` (stock hosts + the 6 update domains) and mounts it
  over `/etc/hosts` at boot (no-ops if another sink is already mounted). Applied live
  2026-11-02 (no reboot, no interruption) and deployed for future boots. Source:
  `tools/tvhome-watcher/init.d-99-block-update-domains`. Undo: `umount /etc/hosts`
  (until reboot) or remove the init.d script (permanent).
  **Net result: reboots stay unblocked for apps, firmware updates stay blocked.**
- Verified working after the changes: Disney+ (played content), family use normal.

## 2026-11-02 night — first test window: blocks ON, Disney boots to home; SCREENSAVER found as boot-killer

**Test:** LG (500 domains) + Glasshouse full on top (Oct 31 layering), real reboot,
fresh Disney+ launch → **reached the FULL HOME SCREEN (~12–13 min)**. No stall, no
device-layer errors, nothing Disney-relevant blocked. The Oct 31 "blocks ON → stall"
did NOT reproduce (single test; Peacock/ESPN/Max untested so far).

**New root-cause candidate for "stuck on loading screens": the screensaver.**
- With no *input* events (luna launches don't count), the TV's screensaver engages
  after ~2 min and **suspends the app mid-boot** (`WAM SUSPEND_WEBPAGE`, incl.
  `m_suspendAtLoad`). Dismissing it (`turnOnScreen`) does **NOT** resume the app —
  it stays frozen on the loading screen. Only a launch/foreground event resumes it
  (`APP_RELAUNCH` → `RESUME_WEBPAGE`).
- Long boots (≥8–13 min) + no remote input → screensaver → frozen spinner. This
  matches the family's "stuck on loading screen" reports better than blocklists.
- Once resumed and active, no screensaver re-engaged for 10+ min.
- **Fix candidates:** `enableBackgroundRun: true` in the affected apps'
  `appinfo.json` (boots continue while suspended); lengthen/disable the screensaver
  idle timer (setting key not yet found); watch-and-resume guard (test-only).

**Also confirmed:** (a) GH server keeps a minimal table mounted even with adblock
off while HBC's update flag is set; (b) boot firmware gap — 99- no-ops at boot (HBC
mount present), so snu-dev/nsu coverage depends on GH's foreign lines; 99- should
verify all 6 present instead of blindly no-oping; (c) LG's disable/remove can't
unmount its layer when another tool's table is on top (marker invisible) — unwind
manually.

**State restored:** Nov 2 evening unblocked state (LG autostart off, GH off, 99-'s
6-domain hosts mounted). Full record: `staging/tests/RESULTS.md`, plan +
harness: `staging/tests/BISECT-PLAN.md`, `staging/tests/tv-test.sh`.

## 2026-11-02/03 — session 2: BOOT TIME is the real problem; blocks implicated; trap tool built

**The headline:** Disney+ cold boot takes **~20s with blocks OFF** but **stalls (90s+,
effectively forever) with blocks ON** — user-verified. A 12-minute boot is not acceptable;
target is ~20s. So the next session's job is to find which blocked domain(s) slow the boot
and lift them strategically.

**Evidence gathered:**

- Blocked-domain TCP connects fail in **0.04s** — sinks are fast-fail, no network timeouts.
- 43 MB memory dump of the stalled app: **zero references to any blocked domain** — the app
  is not directly contacting them. So it's likely a *system-service* dependency (a luna
  call that waits on a blocked domain) or something subtler. Unresolved.
- **`sink-trap.js`** (new, in `staging/tests/`): a node listener on loopback 80/443 that
  logs every connection hitting a blocked-domain sink (SNI/Host in hex). Both `0.0.0.0`
  and `127.0.0.1` sinks route to it. **Run it with its log in persistent storage** — /tmp
  is wiped on reboot (first capture run's log was lost that way). A clean capture during a
  blocks-ON boot is the top next step.
- `boot-timer.sh` + `edge.py` (screenshot-based boot timing) and `guard-app.sh`
  (screensaver dismiss+resume guard) added to `staging/tests/`.
- CDP/devtools: port 9998 lists only `inspectable` apps; flipping Disney's appinfo
  `inspectable` + relaunch didn't expose it (sam rescan needed — untried). Appinfo
  reverted, original saved locally.
- The bokeh screensaver seen in session 1 was **Glasshouse's custom saver**; user switched
  to LG native. `screenSaverEnabled` was toggled off for tests and restored on.

**Firmware-guard fix (done + boot-verified):** the old 99- script no-op'd whenever any
`/etc/hosts` mount existed — but HBC mounts a table with only 4 of the 6 update domains,
and the Glasshouse server mounts its own 4-domain table seconds later. New version verifies
all 6 present and tops up (preserving current content), with a background re-check worker
for the GH race. Reboot-tested: all 6 blocked, ad blocks off, LG/GH autostart off.

**Next session plan:**
1. Re-run the trap capture on a blocks-ON Disney boot (log to `/var/lib/webosbrew/`) →
   the SNI/Host list = the culprit domains → lift them (test boot time after each).
2. If the trap stays empty → the slowness isn't blocked-domain connections; pivot to
   luna-level investigation (`ls-monitor` on the stalled app; check service calls that
   never return) and re-verify the differential (screen state, cold/warm caches).
3. `enableBackgroundRun: true` experiment (backup appinfo first) — targets the
   screensaver-suspend freeze.
4. Test whether the LG-native screensaver also suspends mid-boot (session 1's mechanism).
5. Decide the durable single-owner blocking design once the exception set is known.

**State left (family-safe, boot-verified):** unblocked except the 6 firmware domains;
LG autostart off; GH adblock off; screensaver native + enabled; Disney appinfo original;
trap/guards killed; launcher stack up. Full records: `staging/tests/RESULTS.md`,
`staging/tests/BISECT-PLAN.md`, session log `staging/logs/session-2026-11-02.md`.

## Key files / context

- Session log: `staging/logs/session-2026-10-27.md`
- Stack README + per-layer undo: `tools/tvhome-watcher/README.md`
- Fix hook source: `tools/tvhome-watcher/init.d-fix-tvmanufacturer`
- SSH: `ssh -i staging/keys/lgtv_ed25519 root@192.168.1.184`
  Launch an app:
  `ssh -tt -i <key> root@<tv> "luna-send -n 1 -w 10000 luna://com.webos.applicationManager/launch '{\"id\":\"<appid>\"}'"`

## Hard rules (unchanged)

- No firmware updates. No writes to read-only system partitions. No LG Developer
  Mode app. Everything stays reversible.

