# RESULTS — 2026-11-02 evening test window (~45 min)

## Test: Disney+ fresh boot with FULL blocking (LG 500 + GH on top), after real reboot

**Setup:** LG boot apply enabled + GH adblock 'full' → rebooted. Boot layering verified:
HBC (4 update domains) → LG (500 sinks) → GH on top (its ~50-domain list effective;
snu-dev/nsu kept as foreign). `tags.tiqcdn.com` unblocked as intended.

**Result: SUCCESS — Disney+ reached the FULL HOME SCREEN (~12–13 min wall).**
No stall. No device-layer errors. No failed fetches to blocked domains (nothing
Disney-relevant is blocked — checked /etc/hosts). App JS ran (chunks executed,
Datadog RUM context built with profile data).

## Key discovery: the screensaver is a boot-killer

- The TV's screensaver engages after ~2 min of **no input events** (our luna
  launches don't count as input). The reboot → luna-launch sequence had zero
  physical input, so the screensaver engaged mid-boot.
- On screensaver engage, webOS **suspends the app mid-boot** (`WAM SUSPEND_WEBPAGE`,
  incl. "m_suspendAtLoad: true" when it happens at page load).
- **Dismissing the screensaver (turnOnScreen) does NOT resume the app.** It stays
  suspended → frozen on its loading screen (spinner still painted, JS frozen).
  Only a launch/foreground event resumes it (`APP_RELAUNCH` → `RESUME_WEBPAGE`).
- With a guard that dismissed + re-launched on each screensaver event, the app
  booted to home with no further interruptions (no screensaver for the next 10 min).

**This is a very plausible mechanism for the family's "stuck on loading screen"
reports:** long boot (≥8–13 min) + no input for ~2 min → screensaver → app
suspended → screen shows a frozen spinner indefinitely.

**Fix candidates:**
1. `enableBackgroundRun: true` in the affected apps' `appinfo.json` (plaintext,
   writable; backup first) — boots continue while suspended. (Documented candidate.)
2. Find + lengthen/disable the screensaver idle timer (setting key TBD — not in
   settingsservice category "general" under screenSaverTimer).
3. Watch whether it re-engages after a launch (today it didn't once resumed+active).

## Oct 31 "blocks ON → stall" did NOT reproduce

Same layering (LG + GH on top) as Oct 31, fresh boot, Disney booted to home.
Caveat: single test, Disney only. Peacock/ESPN/Max not tested today (boot time
budget). Next: repeat for Peacock/ESPN/Max with the same guard.

## Also confirmed today

- GH server keeps a minimal table mounted (its marker + HBC 4 update domains +
  foreign snu-dev/nsu) even with adblock 'off' while HBC's update flag is set.
- Boot-time firmware protection gap (from prep analysis, now verified): at boot
  HBC mounts stock+4; 99- no-ops (any mount present); GH's table has 4 + snu-dev/nsu
  via foreign lines. So at boot all 6 may be covered via GH's table — but if GH
  doesn't mount (server failure), 99- never runs → only HBC's 4. The 99- guard
  should check all 6 present instead of no-oping on any mount.
- Unmount ordering gotcha: LG's `disable`/`remove` can't unmount its layer when
  another tool's table is on top (its marker isn't visible). Manual unwinding was
  needed (umount GH → LG visible → umount LG → HBC tmpfs → umount → stock).

## State left on TV (restored)

Operator's Nov 2 state: LG boot apply disabled (autostart=off), GH adblock off,
`/etc/hosts` = 99-'s `hosts-firmware` (stock + 6 update domains) mounted.
Guard process killed. Disney+ left on its home screen.

## Second test (same evening, +10 min): Peacock, blocks ON — INCONCLUSIVE (still booting at cutoff)

- Setup: LG applied + GH full (effective = GH list on top), guard running, fresh launch.
- App loaded `tv.clients.peacocktv.com/lg.html` but was **suspended at load**
  (`m_suspendAtLoad: true`) — screensaver state at launch time (launch came while the
  screensaver had engaged during Disney's idle). Guard (power-based) missed it at first
  because power returned Active while the app stayed suspended; manual relaunch +
  a later guard dismissal resumed it (`RESUME_WEBPAGE` 20:26:31/33).
- Still on Peacock splash ~2.5 min after resume when the window ended → **inconclusive,
  likely just slow** (needs a longer clean run).
- Learning: the guard must be **app-state aware** (resume when the app is suspended,
  not only when power is Screen Saver) — or better, prevent screensaver engagement
  entirely for tests (find the idle setting) / use `enableBackgroundRun`.

## State restored (both tests)

LG autostart off, GH off, `/etc/hosts` = 99-'s firmware file (483 B, 6 update domains),
guards killed. Matches the Nov 2 evening state.

## Second window (2026-11-02 late evening) — BOOT-TIME investigation

### Timing differential (clean, screensaver disabled for tests)

- **Blocks OFF** (only 6 firmware domains): Disney+ killed + relaunched → **home in ~20s**
  (edge-energy detector: `boot-timer.sh` + `edge.py`; home edge ≈ 5–7, splash ≈ 2–3).
- **Blocks ON** (LG 500 + GH on top): same protocol → **stuck on splash 90s+** (aborted).
  User confirmed the slow/stuck boot visually.
- Blocked-domain TCP connects fail in **0.04s** (no timeouts) — sinks are fast-fail.
- 43 MB memory dump of the stuck app: **ZERO references to any blocked domain**
  (lgsmartad/ibs/lgtvcommon/lgtvsdp/smartclip/yumenetworks/alphonso/tiqcdn/…). The app
  is not directly contacting blocked domains. Mechanism still unknown — system-service
  dependency? luna call waiting on a blocked domain? Needs the trap capture.

### New tooling built this window

- **`sink-trap.js`** — node listener on loopback 80/443 (v4+v6) that logs every connection
  that hits a blocked-domain sink (SNI/HTTP Host in hex). Verified: both `0.0.0.0` and
  `127.0.0.1` sinks route to it. **Write its log to persistent storage** — /tmp is wiped by
  reboots (learned the hard way; the first capture run's log was lost to a reboot).
- **`boot-timer.sh` + `edge.py`** — automated boot-time measurement via screenshots.
- **`guard-app.sh`** — screensaver dismiss+resume guard (target app as arg).
- CDP/devtools: port 9998 is open but lists only `inspectable` apps. Setting
  `"inspectable": true` in Disney's appinfo.json + relaunch did NOT expose it (sam likely
  needs a rescan — untried). Appinfo reverted (original saved locally as
  `disney-appinfo-original.json`).

### Screensaver

- The screensaver during the first window's tests was **Glasshouse's custom one (bokeh)**
  (GH stages QML savers over com.webos.app.screensaver). User switched back to LG native.
- `screenSaverEnabled` was set **off** during timing tests, then **restored to on**.
- Native screensaver's suspend behavior not yet tested.

### 99- firmware guard fixed + boot-verified

Old guard "any /etc/hosts mount → exit" was wrong (HBC mounts 4 of 6 domains at boot; GH
server mounts its own 4-domain table seconds later). New version: verify all 6 present,
top up if missing (preserving current content), plus a background re-check worker
(+15/+45/+105s) for the GH race. Deployed, live-tested, **reboot-tested**: after reboot all
6 firmware domains blocked, ad blocks off, LG/GH autostart off. Log:
`/var/lib/webosbrew/update-domains.log`.

### State left on TV (family-safe, boot-verified)

Unblocked except the 6 firmware domains; LG autostart off; GH adblock off; screensaver
native + enabled; Disney appinfo original; trap/guards killed; launcher stack up.


## Harness fixes (cumulative)

- `tv-test.sh` state check: tab-aware domain matching (GH uses tabs).
- `nuke`/`ps`: self-match exclusion (scanner no longer kills its own shell).
- App kill for cold boots: use the `running` luna list for the webprocess PID
  (`luna-send luna://com.webos.applicationManager/running`) — /proc scans can't
  map renderer PIDs to app ids.
