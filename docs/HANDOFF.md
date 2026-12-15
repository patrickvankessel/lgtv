# HANDOFF — LGTV Project (fresh-session orientation)

**Date:** 2026-11-05 · **Status:** **ROOTED 2026-10-27**, Glasshouse serving,
home screen = custom launcher takeover (v1.0.6 + loopback helper — see
`docs/LAUNCHER-STACK.md`; source at `tools/webos-launcher`, stack scripts +
README at `tools/tvhome-watcher`).

**Active incident:** none — the 2026-11-05 blank launcher home is **RESOLVED**.
Launcher v1.0.6 (latch removed, refetch on visibility/relaunch, boot script
waits for the helper port) deployed and verified on two consecutive cold
boots. Details: `staging/logs/session-2026-11-06-launcher-fix.md`; incident
record: `docs/INCIDENT-2026-11-05-launcher-blank.md`. Optional leftover:
watcher-side helper liveness (plan C) — not implemented. Launcher repo work
is committed (`176b07c`) and pushed (2026-12-15) to our fork
**`patrickvankessel/webos-launcher`**.

Earlier status (2026-10-27): Phases 0–3 complete and verified across full
reboots (key-only SSH, telnet off, update domains blocked, Glasshouse
serving). LG Content Store fixed (lgrecommends unblock) — installs + updates
verified; re-apply notes in `docs/OFFICIAL-APPS.md`. Remaining: Phase 4
privacy/debloat config, router-level domain blocking, 1–2 week steady-state
watch. Session records: `staging/logs/session-2026-10-27.md`,
`staging/logs/session-2026-11-02.md`.

**Open investigation:** app boot TIME. Disney+ cold-boots in **~20s with blocks off** but
stalls (90s+, effectively forever) with the host blocklists on — so some blocked domain(s)
still matter, and the target is fast boots with maximal blocking. (The original
Disney+/Peacock "stuck on loading" had two causes, both fixed: the missing
`tv.model.TVManufacturer` config, boot hook `30-fix-tvmanufacturer`, and the blocked
`tags.tiqcdn.com`.) Session-1 also found the **screensaver suspends app boots** (~2 min
idle, no auto-resume) — a major false "stuck" cause. Tooling for the next session:
`staging/tests/sink-trap.js` (logs blocked-domain connection attempts), `boot-timer.sh`
(boot-time measurement), `guard-app.sh` (screensaver guard). **Current TV state: unblocked
except the 6 firmware domains (boot-verified).** See `docs/HANDOFF-DISNEY-PEACOCK.md`.

**2026-12-15 session (takeover window + app kills):** `systemctl restart sam` kills
running apps but is REQUIRED for the swap (without it sam relaunches the stock *native*
home — black screen; verified). Takeover script v3 deployed: persistent logs,
sam/eim readiness gate, **conditional launch** (never launches home over a user app;
verified live — HDMI1 boot stood down). Watcher: boot loop no-fight + helper liveness
check. Residual: apps launched in the ~20–40 s window still die at the restart — next
fix is running the takeover earlier in boot. Full record:
`staging/logs/session-2026-12-15.md`.

Read this first, then `docs/RECOVERY.md` before touching the TV.

---

## Goal

Root the LG **OLED77C1PUB** (77" C1, 2021, US) with **SlopBro**, install
**Homebrew Channel**, then **Glasshouse** — to kill telemetry/ads and get a
de-bloated, simple TV. Keep it reversible.

## Key facts (memorize these)

| Thing | Value |
|---|---|
| TV model | `OLED77C1PUB` — 77" C1, 2021, US, webOS `6.5.3-47 (kisscurl-koli)` |
| Firmware | `03.53.45` — last rootable build for this platform. **Never update.** |
| OTAID | `HE_DTV_W21O_AFABATAA` (verify after root via `/var/run/nyx/device_info.json`) |
| TV IP | `192.168.1.184` (Wi-Fi) — **DHCP, may move**; re-find with `scripts/find-tv.sh` |
| TV MACs | wired `74:E6:B8:2C:99:80` · wireless `64:CB:E9:2B:95:10` |
| Home LAN | `192.168.1.0/24`, router `192.168.1.1` |
| This machine | Ubuntu 22.04 VM on Hyper-V, **NAT'd**: `172.26.61.220/20`, gw `172.26.48.1` — cannot receive inbound from the TV |
| Exploit | SlopBro only — every other exploit (faultmanager, DejaVuln, crashd, WTA, ASM, RootMyTV) is **patched** at 03.53.45 |

## The NAT problem and its solution (already implemented + tested)

SlopBro requires the TV to fetch exploit files from the machine running it.
This VM can't receive inbound, so:

- `tools/slopbro/slopbro.py` carries an **8-line local patch**
  (`SLOPBRO_PAGE_URL` env override; diff at `docs/slopbro-tunnel.patch`).
- `scripts/root-tv.sh --tunnel` starts a **cloudflared quick tunnel**
  (`tools/tunnel/cloudflared`), exports the public URL, runs SlopBro.
- Verified end-to-end locally: fetched `index.html` (text/html) + `autoroot.sh`
  through a live tunnel; SlopBro's request tracker logged both.
- Alternatives if ever preferred (documented in `docs/RESEARCH.md`): Windows
  host `netsh portproxy`, or bridging the VM's Hyper-V adapter (needs VM reboot).

## Staged artifacts (sha256-verified)

- `staging/ipk/org.webosbrew.hbchannel_0.7.3_all.ipk` — Homebrew Channel
- `staging/ipk/io.github.rorygallagher2024.lg-webos-dashboard_0.118.0_all.ipk` — Glasshouse
- `staging/packed/slopbro_packed_v0.1.0.py` — SlopBro single-file fallback
  (upstream release, verified byte-identical to a rebuild from our clone's
  `v0.1.0` tag) + `slopbro_packed_v0.1.0-lgtv-patch.py` (tunnel-patched build;
  see `staging/packed/PROVENANCE.md`)
- `staging/ipk/SHA256SUMS` — checksums; manifests kept alongside
- `tools/slopbro/` clone @ `21023d5` (+ tunnel patch) · `tools/glasshouse/` clone @ `a1b93a2`

## Remaining work (post-root, see `docs/PLAN.md`)

1. **Phase 4 — privacy + debloat config** in Glasshouse tabs, small increments,
   test the TV after each batch (ACR/ad tracking off, ad blocker on, hide
   tiles, uninstall unwanted apps — uninstalls are the one permanent action).
2. **Router-level blocking** of all 6 update domains (HBC's hosts block covers
   only 4 of 6 and applies late in boot). List in `docs/PLAN.md` Phase 0.
3. **Phase 5 — steady state** 1–2 weeks: use the TV normally, watch for
   weirdness (input switching, CEC, standby); keep HBC/Glasshouse updated.
4. **Launcher repo** — `176b07c` pushed 2026-12-15 to our fork
   `patrickvankessel/webos-launcher` (project repo `patrickvankessel/lgtv`,
   launcher as submodule). Optional plan C: watcher-side helper-liveness
   check.

## Watch for (known risk from SlopBro's tracker)

- **slopbro#7**: our exact OTAID/firmware/region has one unresolved failure
  report (77" G1): pairing+launch succeed but the TV never fetches the page —
  symptom is the log hanging at "waiting for all tracked files". Mitigations in
  RUNBOOK: PC firewall (n/a with tunnel), re-run, try `--webos-version 6`
  explicitly, `voiceweb` app fallback, HTTPS tunnel (already our path).
  Not fatal — the TV stays stock if it fails.
- HBC not appearing after root → Quick Start+ was still on.

## Hard rules (each is a brick/permanent-loss trigger)

1. Never write read-only system partitions (kernel/rootfs/TVSERVICE).
2. Never run `chattr` on the TV.
3. Never install LG's Developer Mode app while rooted.
4. Never update firmware. Never port-forward the TV.
5. Quick Start+ stays off through rooting + verification.

## Fresh-session verification checklist

```bash
cd /root/lgtv
ls docs staging/ipk tools/tunnel        # staging intact?
(cd staging/ipk && sha256sum -c SHA256SUMS)   # artifact integrity
git -C tools/slopbro status --short     # expect: M slopbro.py (the tunnel patch)
scripts/find-tv.sh                      # TV still at 192.168.1.184?
```

## File map (docs)

| File | What |
|---|---|
| `README.md` | overview, layout, ground rules |
| `docs/PLAN.md` | 6 phases, gate + rollback per phase |
| `docs/RUNBOOK.md` | rooting-day commands, tunnel flow, troubleshooting |
| `docs/RECOVERY.md` | failsafe, uninstall ladder, support contacts |
| `docs/RESEARCH.md` | exploit status, C1 confirmations, network topology finding |
| `docs/TV-INFO.md` | filled TV identity + network facts |
| `docs/LAUNCHER-STACK.md` | custom home stack: source, build/deploy, fix history |
| `docs/INCIDENT-2026-11-05-launcher-blank.md` | blank-home incident: evidence, root cause, resolution |
| `staging/logs/session-2026-11-06-launcher-fix.md` | v1.0.6 fix: deploy + two-boot verification record |
| `docs/HANDOFF-DISNEY-PEACOCK.md` | app boot-time investigation (blocked domains) |
| `docs/OFFICIAL-APPS.md` | LG Content Store unblock notes |
| `docs/slopbro-tunnel.patch` | the local SlopBro patch diff |
| `tools/webos-launcher/` | launcher source (fork; working tree == deployed v1.0.5) |
| `tools/tvhome-watcher/` | takeover/watcher/helper scripts + stack README |
| `scripts/root-tv.sh` | preflight + slopbro (+ `--tunnel`) |
| `scripts/find-tv.sh` | LAN scan for the TV (LG signature check) |
