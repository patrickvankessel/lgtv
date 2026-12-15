# BISECT PLAN — app loading stalls vs domain blocking (2026-11-02)

> **STATUS 2026-11-03:** priorities revised after session 2. The problem is now **boot
> TIME** (~20s with blocks off, stuck with blocks on). New primary method: the
> **sink-trap capture** (`sink-trap.js` — log connections hitting blocked-domain sinks,
> with SNI/Host). Next: one clean blocks-ON capture run (persist the log!), then lift
> culprit domains and re-measure with `boot-timer.sh`. Blind bisect only if the trap is
> empty. Also queued: `enableBackgroundRun` experiment, native-screensaver suspend test.
> See `RESULTS.md` for everything observed so far.

Goal: **maximal, consistent, durable blocking with all apps working.**
Find the minimal exception set (blocked domains that break app boots), then rebuild
blocking on a single deterministic owner + boot-time verification.

## Current baseline (verified 2026-11-02 ~18:00, TV uptime from 17:24 boot)

- LG boot apply disabled (`disabled/50-lifesgoodwithoutspying`), GH adblock flag deleted.
- `/etc/hosts` = `/var/lib/webosbrew/hosts-firmware` (stock + 6 update domains) — mounted by 99-.
- HBC update flag on; config hook (TVManufacturer) on; launcher stack on.
- Family uses TV; Disney+ foreground, working.

## Mechanism summary (verified by reading both codebases + TV state)

Boot layering of `/etc/hosts` (each layer mounts over the previous):

1. **HBC `startup.sh`** (before init.d): mounts `/tmp/hosts` = stock + **4** update domains
   (snu, su-dev, su, su-ssl). No marker.
2. **`50-lifesgoodwithoutspying`** (if enabled): `cp /etc/hosts` + its sinks (0.0.0.0/::) →
   mounts. Base inherits whatever was underneath. ~500 domains (conf: defaults + thinq + lgchannels).
3. **`50-tvweb`** (GH): if `adblock_enabled` flag exists → rebuilds `adblock_hosts` = its list
   + HBC update hosts + non-sinkhole foreign lines → mounts. **LG's sinks are dropped**
   (sinkholes are "own" lines) → when GH is on top, effective = GH's ~50-domain list only.
4. **GH server start** (`checkBootAdBlock`): `need = mode!=='off' || hbc_update_flag`.
   If `need` → rewrites `adblock_hosts`; if its marker not in `/etc/hosts` → mounts (logs
   "adblock: restored..."). **Mystery: no "restored" log since Oct 28 boots** — mount may be
   failing silently (try/catch swallows; log only on success). TEST LIVE.
5. **`99-block-update-domains`**: **no-ops if ANY mount is over /etc/hosts.** At boot HBC's
   mount is always there → 99- never runs at boot. **Gap: `snu-dev.lge.com` + `nsu.lge.com`
   are only in 99-'s 6-domain list → likely UNBLOCKED at boot.** Verify + fix.

Effective-set outcomes (verified logic):
- LG on top → LG's ~500 domains + base (HBC 4, maybe 99-'s 6 if it was underneath).
- GH on top → GH's ~50 domains + HBC 4 (+ snu-dev/nsu only if they were foreign lines underneath).
- Oct 28 success = LG list effective. Oct 31 stall = GH list effective. **Bisect GH's list first.**

## State control (live, no reboot needed)

```sh
# Life's Good (owner: nospy-ctl.sh)
LG=/media/developer/apps/usr/palm/applications/ooo.lew.lifesgoodwithoutspying/init
sh $LG/nospy-ctl.sh apply            # apply now (live)
sh $LG/nospy-ctl.sh set domains.X on|off   # toggle a category + re-apply
sh $LG/nospy-ctl.sh disable          # unmount + remove boot autostart
sh $LG/nospy-ctl.sh status           # state summary

# Glasshouse (owner: flag file; server applies live)
echo ads > /var/lib/tvweb/adblock_enabled    # on (ads tier)
echo full > /var/lib/tvweb/adblock_enabled   # on (everything)
rm /var/lib/tvweb/adblock_enabled            # off
# server applies on toggle via dashboard; for CLI: restart server or use HTTP API

# 99- firmware guard
sh /var/lib/webosbrew/init.d/99-block-update-domains   # live apply
umount /etc/hosts                                       # undo top layer only!

# Raw bisect override (full control, our own table):
#   scp local hosts file -> /tmp/test-hosts; mount --bind /tmp/test-hosts /etc/hosts
#   edit file in place (mounted content follows); umount to revert to layer below.
```

Always verify after each change: `tv-test.sh state` (markers + mount + key domains).

## Test protocol (anti-confounder)

1. Nobody touches the TV during a test (suspension pauses boots — biggest false positive).
2. `tv-test.sh nuke <appid>` then `launch <appid>` — fresh boot each time.
3. Wait the FULL timeout: slow boots exist (Disney ≥8 min, Max ~7 min). Screenshot every ~2 min.
4. Verdict: WORKING (home/profile/content visible) vs STALLED (loading screen persists,
   console shows device-layer errors or failed fetches). Check `fg` — never diagnose a
   backgrounded app.
5. Capture during each test: `tv-test.sh snap <label>` (state + hosts + console + netstat).
6. One variable at a time. Log every result in RESULTS.md.

App IDs: Disney `com.disney.disneyplus-prod` · Peacock `com.peacock.tv` · ESPN
`com.espn.espnplus-prod` · Max `com.wbd.stream` · Hulu `hulu` · Netflix `netflix` · Prime
`amazon` · YT `youtube.leanback.v4` · YTTV `youtube.leanback.ytv.v1` · Spotify
`spotify-beehive` · Paramount+ `com.cbs-all-access.webapp.prod` · discovery+
`com.discovery.dplus` · Store `com.webos.app.discovery`

## Phases

**A — reproduce + name the domain (fastest path).**
- A1: LG apply (current conf) → GH full on top (= Oct 31 state) → nuke+launch Disney.
- Stalled? → snap console + netstat → any `net::ERR_` / failed fetch URL names the domain(s).
- Working? → try ESPN/Peacock/Max; if all work, the Oct 31 state is not reproducible live —
  try after a real reboot (boot-only dependency?).

**B — bisect (only if console doesn't name it).**
- B1: GH list only (~50 domains) → Disney. Bisect GH's list (binary search with raw override).
- B2: LG only → Disney. Then categories in suspect order:
  smartad (ibs/lgeapi/emp) → dashboard (cdp/service/rdx2) → telemetry → sdp → lgchannels/thinq.
- B3: candidate spot-checks: update domains (temp unblock), `ibs.lgappstv.com`,
  `us.lgsmartplatform.com`/`us.lgeapi.com`, `rdx2.lgtvsdp.com`, `cdpsvc`.

**C — target config + full validation.**
- Build max-block config + minimal exceptions. Test ALL apps above (fresh boot each).
- Reboot ×2 → verify boot applies + apps work. Capture boot layering timeline.

**D — durability + consistency (the real deliverable).**
- Single owner for /etc/hosts. Options: (a) GH custom list mode=replace (server-owned,
  survives LG updates, SDP grace built in); (b) LG owner (recurring re-apply drill after LG
  updates); (c) our own init.d owner script (curated list in /var/lib/webosbrew).
- Fix 99- gap: don't no-op blindly — if `/etc/hosts` lacks any of the 6, regenerate from
  current content + mount (preserve underlying blocks).
- Deterministic mount order; health-check script (config key present, launcher-service,
  blocklist markers + update domains) logging at boot; docs updates (OFFICIAL-APPS,
  HANDOFF-DISNEY-PEACOCK, tvhome-watcher README, session log).

## Open questions

- GH server boot mount: silent failure? (no "restored" log since Oct 28). Test live.
- Is the Oct 31 stall reproducible live (no reboot), or boot-only?
- Which domain(s) actually break Disney-family boots? (the whole point)
- `checkUpdateOnLaunch: true` on all store apps — is the launch-time check fatal when blocked?
- Does the family need ThinQ (currently `domains.thinq=on`)? LG Channels (`domains.lgchannels=on`)?

## Harness

`staging/tests/tv-test.sh` — state / fg / snap / launch / close / nuke / shot / console /
netstat / ps. Screenshots → `staging/tests/shots/`, snapshots → `staging/tests/<ts>-<label>/`.
