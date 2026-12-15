# LGTV Project — Rooted 2021 C1: debloat, anti-telemetry, custom launcher

Target TV: **LG OLED77C1PUB** (77" C1, 2021, US), webOS `6.5.3-47
(kisscurl-koli)`, firmware **03.53.45**, OTAID `HE_DTV_W21O_AFABATAA`.
Goal: de-bloated, ad-free, telemetry-free TV.

**Status (2026-11-06): ROOTED + RUNNING THE FULL CUSTOM STACK.**

- Rooted **2026-10-27** via SlopBro → Homebrew Channel 0.7.3 (key-only SSH,
  telnet off, update domains blocked at the boot-hook level).
- **Glasshouse** 0.118.0 serving on `:8080` (installed via `deploy.sh`).
- Home screen: **custom launcher fork v1.0.6** under a RAM home takeover
  (`docs/LAUNCHER-STACK.md`). The 2026-11-05 boot-race incident is fixed and
  verified across two consecutive cold boots
  (`docs/INCIDENT-2026-11-05-launcher-blank.md`,
  `staging/logs/session-2026-11-06-launcher-fix.md`).
- Remaining: Glasshouse Phase-4 privacy/debloat config, router-level domain
  blocking, steady-state watch — `docs/PLAN.md`.

**Fresh session? Read `docs/HANDOFF.md` first.**

**Repos:** project → `github.com/patrickvankessel/lgtv` · launcher fork →
`github.com/patrickvankessel/webos-launcher` (submodule; `upstream` remote kept
for merges — never push there).

## Layout

```
/root/lgtv/
├── README.md              ← you are here
├── docs/
│   ├── HANDOFF.md         ← fresh-session orientation (read first)
│   ├── PLAN.md            ← phases, status, rollback strategy
│   ├── RUNBOOK.md         ← rooting-day commands (executed 2026-10-27; kept as record)
│   ├── RECOVERY.md        ← recovery ladder, never-do rules, support contacts
│   ├── RESEARCH.md        ← exploit status, C1 confirmations, network topology
│   ├── TV-INFO.md         ← TV identity, network facts, post-root state, change log
│   ├── LAUNCHER-STACK.md  ← custom home stack: source, build/deploy, fix history
│   ├── INCIDENT-2026-11-05-launcher-blank.md  ← blank-home incident + resolution
│   ├── HANDOFF-DISNEY-PEACOCK.md              ← app boot-time investigation
│   ├── OFFICIAL-APPS.md   ← LG Content Store unblock notes
│   └── slopbro-tunnel.patch                   ← local SlopBro patch diff
├── scripts/
│   ├── root-tv.sh         ← preflight + slopbro (+ --tunnel mode)
│   └── find-tv.sh         ← locate the TV on the LAN if its DHCP IP moved
├── staging/
│   ├── ipk/               ← HBC + Glasshouse IPKs (sha256-verified) + SHA256SUMS
│   ├── packed/            ← slopbro single-file fallbacks + PROVENANCE.md
│   ├── keys/              ← SSH key (gitignored)
│   ├── logs/              ← session records (2026-10-27, 2026-11-02, 2026-11-06)
│   └── tests/             ← boot-time tooling (sink-trap, boot-timer, guard-app)
└── tools/
    ├── slopbro/           ← clone + tunnel patch (deployed; local patch documented)
    ├── webos-launcher/    ← launcher fork source (v1.0.6, committed 176b07c)
    ├── tvhome-watcher/    ← takeover/watcher/helper scripts + stack README
    ├── glasshouse/        ← clone (server deployed)
    └── tunnel/cloudflared ← quick-tunnel binary (used during rooting)
```

## Component versions

| Component | Version | Source | Notes |
|---|---|---|---|
| Homebrew Channel | `0.7.3` | webosbrew/webos-homebrew-channel | installed 2026-10-27 |
| Glasshouse | server `0.118.0` (`a1b93a2`), TV app 1.0.0 | rorygallagher2024/glasshouse | via `deploy.sh` |
| Launcher fork | `1.0.6` | `tools/webos-launcher` (partridgeworks fork) | committed `176b07c`, **not pushed** |
| SlopBro | main @ `21023d5` + tunnel patch; packed `v0.1.0` | throwaway96/slopbro | provenance in `staging/packed/PROVENANCE.md` |

## Quick start

1. **Fresh session? Read `docs/HANDOFF.md` first** — it's the cold-start orientation.
2. Current state + phases: `docs/PLAN.md` and `docs/TV-INFO.md`.
3. Home-screen stack (the most actively developed part): `docs/LAUNCHER-STACK.md`.
4. Before touching the TV: `docs/RECOVERY.md`.

## Ground rules (non-negotiable)

1. **Never write read-only system partitions** (kernel, rootfs, TVSERVICE) — guaranteed brick.
2. **Never run `chattr` on the TV** — can permanently lose shell access, factory reset won't fix it.
3. **Never install LG's Developer Mode app while rooted.**
4. Do not update firmware. Ever. (03.53.45 is the last rootable build for this platform.)
5. TV stays on the trusted LAN. Never port-forward anything on it.
6. Quick Start+ stays off (real reboots; boot hooks depend on them).
