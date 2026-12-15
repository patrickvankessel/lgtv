# PLAN — Phased execution + rollback strategy

Each phase ends with a verification gate. Do not proceed past a failed gate.
Rollback for every phase is listed next to it.

> **Status 2026-11-06:** Phases 0–3 are complete (rooted 2026-10-27; HBC,
> key-only SSH, telnet off, Glasshouse serving; home screen runs the custom
> launcher takeover — see `docs/LAUNCHER-STACK.md`). Phase 4 is partially
> done (launcher + debloat boot hooks live; Glasshouse privacy tabs and
> app-level debloat config still pending). Phase 5 steady-state watch
> ongoing. The checklists below are kept as the original plan of record.

---

## Phase 0 — Preflight (no changes to TV)

- [ ] Fill in `docs/TV-INFO.md` (model, OTAID, firmware, region, IP, MAC).
  - Model + firmware: press **Mute ×3** on the remote (hidden menu), or
    Settings → General → Devices → TV Management → TV Information.
  - Confirm firmware is still **03.53.45** and it says **webOS 6.x (kisscurl)**.
- [ ] **Quick Start+ OFF** (Settings → General → Devices → TV Management).
- [ ] TV and PC on the same LAN / subnet. No guest network, no AP isolation.
- [ ] PC prerequisites: `python3` (3.8+), `ping`, and the `tools/slopbro` clone.
- [ ] Verify TV reachability from PC: `ping <tv-ip>` and port 3001 open
      (`nc -z <tv-ip> 3001`).
- [ ] Decline any firmware update prompts. Optionally block LG update domains
      on the router now: `snu.lge.com`, `su.lge.com`, `su-ssl.lge.com`,
      `snu-dev.lge.com`, `su-dev.lge.com`, `nsu.lge.com`.
- [ ] Read `docs/RECOVERY.md` fully.

**Rollback:** nothing changed. Walk away any time.

---

## Phase 1 — Root with SlopBro

- [ ] `scripts/root-tv.sh <tv-ip>` (or run slopbro directly, see RUNBOOK).
- [ ] Accept the pairing prompt on the TV when it appears.
- [ ] Wait for "Rooting complete" toast on TV + all 4 files served in the log.
- [ ] Homebrew Channel appears on the TV (reboot if it doesn't, with QS+ off).
- [ ] HBC → Settings → **Root status: OK**.

**Gate:** HBC installed, root status ok.
**Rollback:** reboot the TV. SlopBro makes no persistent changes until HBC's
autoroot completes; a failed exploit run leaves nothing behind. If HBC got
installed but you change your mind: uninstall HBC app + reboot (root leftovers
are inert).

---

## Phase 2 — Harden + persistence

- [ ] HBC → Settings → enable **SSH**.
- [ ] Provision SSH key from PC (see RUNBOOK §2). Verify `ssh root@<tv-ip>` works
      with the key.
- [ ] Disable telnet in HBC settings (keep failsafe telnet as the emergency net).
- [ ] Enable **Block system updates** in HBC settings (belt + suspenders with
      the router blocks).
- [ ] Reboot the TV, verify root survives: SSH back in, HBC root status ok.
- [ ] Understand failsafe: a crash during boot auto-opens a telnet shell on the
      next boot with root customizations disabled. Recovery: fix the cause,
      delete `/var/luna/preferences/webosbrew_failsafe`, reboot.

**Gate:** SSH via key works across a full reboot.
**Rollback:** uninstall HBC + reboot. Root leftovers live in `/var/lib/webosbrew`
and the devmode service hook; see RECOVERY.md for a clean removal.

---

## Phase 3 — Glasshouse install

Two install paths, in order of preference:

1. **HBC catalog** — if Glasshouse is listed in the Homebrew Channel repo
   browser, install from there (it self-updates via HBC afterwards).
2. **`deploy.sh`** — from `tools/glasshouse/server/`:
   `./deploy.sh <tv-ip> --app` (uses the SSH key from Phase 2; `--app` adds the
   dashboard tile on first install).

The `staging/ipk/` Glasshouse IPK is the manual fallback (sideload via
`luna-send-pub` on the TV if ever needed).

- [ ] Install via HBC or deploy.sh.
- [ ] Open `http://<tv-ip>:8080/` — dashboard loads.
- [ ] Open Glasshouse on the TV; first-launch setup completes.
- [ ] Decide LAN exposure: dashboard is **no-auth by default** — keep it LAN-only,
      optionally set a token (Glasshouse docs → Security).

**Gate:** dashboard reachable, server survives a reboot.
**Rollback:** uninstall Glasshouse (HBC app → uninstall restores LG Home
automatically; `deploy.sh` installs: run the `tvwebctl` restore commands from
RECOVERY.md), then reboot.

---

## Phase 4 — Privacy + debloat config

Do this in small increments, testing the TV after each batch. Glasshouse makes
nearly everything revertible; use its own tabs.

- [ ] **Privacy tab**: turn off content recognition (ACR), ad tracking limits,
      diagnostics uploads; enable ad/telemetry blocker.
- [ ] **Apps tab**: hide home-screen tiles, uninstall unwanted apps
      (**permanent** — reinstallable from LG Content Store), disable background
      services, stop preloading unused apps.
- [ ] **Screen savers**: replace LG's with a Glasshouse one (optional).
- [ ] **Remote keys**: remap streaming buttons (optional).
- [ ] HBC: disable telemetry options; confirm "Block system updates" still on.
- [ ] Reboot. TV boots clean, no ads on home screen, apps launch.

**Rollback:** per-feature switches in Glasshouse; reboot clears the runtime
mods. Uninstalled apps are the one permanent action — reinstall from LG store.

---

## Phase 5 — Steady state (1–2 weeks)

- [ ] Use the TV normally. Note any weirdness (input switching, CEC, standby).
- [ ] If a Glasshouse feature misbehaves: toggle it off, reboot, report upstream
      (Glasshouse issues).
- [ ] Keep HBC + Glasshouse updated via their own updaters (HBC self-update;
      Glasshouse Server tab).
- [ ] Optional later: Home Assistant MQTT bridge (Glasshouse MQTT tab).

---

## Explicitly out of scope

- Firmware updates or downgrades.
- Anything touching system partitions / bootloader.
- LG Developer Mode app (installing it while rooted can break the system).
- Extending root beyond this TV (no new exploits hunting).

## Escalation / help

- OpenLGTV Discord: https://discord.gg/xWqRVEm (rooting help, brick triage)
- webosbrew Discord: https://discord.gg/xWqRVEm (same invite per webosbrew.org)
- Attach when asking for help: model, OTAID, firmware, `autoroot.log`,
  `slopbro.log`, and what you changed last.
