# RESEARCH — why this path, what we verified

Research date: 2026-10-23. Sources: caniroot dataset (the data behind
cani.rootmy.tv), SlopBro issue tracker, webosbrew docs, rootmy.tv warning page,
Glasshouse repo + docs.

## TV identification

- TV: LG **OLED77C1PUB** (77" C1, 2021, US), webOS `6.5.3-47 (kisscurl-koli)`,
  firmware **03.53.45** (= release 6.5.3-47).
- OTAID (confirmed via caniroot model map): **`HE_DTV_W21O_AFABATAA`**
  (`OLED77C1PUB` → `OLEDC1PUB.AUS` → W21O_AFABATAA, codename `kisscurl`).
  Verify on the TV after root: `cat /var/run/nyx/device_info.json`.
- 03.53.45 appears in the caniroot dataset **only** under 2021 W21* OTAIDs, and
  is the **latest known firmware** for them. Nothing newer is expected.

## Exploit status at 03.53.45 (from caniroot data)

| Exploit | Status on this firmware |
|---|---|
| RootMyTV | patched |
| crashd | patched |
| WTA | patched |
| ASM | patched |
| DejaVuln | patched |
| faultmanager | patched |
| **SlopBro** | **works** (listed as `latest` vulnerable version, no patch) |

Conclusion: SlopBro (jsserver vulnerability, by throwaway96) is the only
software root path for this TV. It installs Homebrew Channel + persistence
automatically. Repo: https://github.com/throwaway96/slopbro (415★, active).

## C1 on 03.53.45 — community confirmations

Confirmed rooted on the same firmware/build:

- OLED55C11LB (EU) — primary confirmation thread (slopbro#1)
- OLED55C17LB (EU) — slopbro#1 comment
- OLED55C1PSA (US) — slopbro#1 comment (2026-10-20)
- OLED55A13LA — slopbro#1 comment
- OLED48C1KNB (KR, fw 06.05.03) — slopbro#42, loaded via `com.webos.app.voiceweb`

## Known caveats / failure reports

- **Our exact OTAID (`HE_DTV_W21O_AFABATAA`) has one unresolved failure** —
  slopbro#7: OLED77G1PUA (77" G1, US, fw 03.53.45.01) — pairing and launch
  succeed but the TV never fetches the exploit page. Same OTAID, same region,
  same firmware, different model line; the reporter verified their network
  thoroughly. No 77" C1PUB reports either way; all C1 successes so far are
  48"/55". If the exploit hangs at "waiting for all tracked files", apply the
  RUNBOOK mitigations (firewall 8080, `--local-ip`, `voiceweb` app, HTTPS
  tunnel) before assuming the worst.
- **"webOS TV Lite"** budget builds (UP-series) have a restricted JS engine
  that blocks the payload (slopbro#7 comment). Not applicable to C1.
- If HBC doesn't appear after rooting: Quick Start+ was on (slopbro#1 comment).
- Plain HTTP over LAN was refused in one context; HTTPS tunnel worked. If the
  TV never calls back to port 8080, this is the fallback.

## Homebrew Channel facts

- Repo: https://github.com/webosbrew/webos-homebrew-channel, staged IPK v0.7.3.
- Provides: root exec service, SSH (dropbear) + telnet, startup hooks
  (`/var/lib/webosbrew/init.d`), failsafe mode (boot crash → emergency telnet),
  telemetry neutering (rdxd/uploadd bind-mounts), update blocking.
- Default root password `alpine` until an SSH key is provisioned.
- Never install the LG Developer Mode app while rooted.

## Glasshouse facts

- Repo: https://github.com/rorygallagher2024/glasshouse, staged IPK v0.118.0
  (also in HBC catalog if listed; docs: https://rorygallagher2024.github.io/glasshouse/).
- Local-only, no cloud, no telemetry of its own. Outbound: MQTT broker, NTP,
  optional GitHub release check. Verified by reading the source.
- Read-only rootfs untouched. Provides per-feature undo
  (`tvwebctl restore-home | restore-keys | restore-glasshouse-home`), server
  version rollback, daily config backups (7 kept).
- Dashboard is **no-auth by default** — LAN only, never port-forward 8080.
- Permanent-by-design actions: app uninstalls (reinstallable from LG store),
  OLED burn-in-protection toggles, configd residue. See docs/TV-CHANGES.md in
  the clone.

## Recovery model (summary, full detail in RECOVERY.md)

- Failsafe telnet (automatic) → SSH shell → factory reset → hardware recovery.
- Brick only from writing system partitions or `chattr` misuse.

## Network topology finding (2026-10-23)

- Home LAN: `192.168.1.0/24`. TV found at **`192.168.1.184`** (Wi-Fi), confirmed
  by LG TLS cert (`CN=LGE TV SSG`) on port 3001 and `Hello world` on port 3000.
- The machine running this project is a **Hyper-V VM behind NAT**
  (`172.26.61.220/20` → host → `192.168.1.1`). Outbound works; **inbound does
  not** — the TV cannot reach the VM, which SlopBro's flow requires (the TV
  must fetch the exploit page + files from the machine running slopbro).
- Solution in use: **cloudflared quick tunnel**. The TV fetches the page from a
  public `https://*.trycloudflare.com` URL that forwards to the local slopbro
  server. A small patch to `tools/slopbro/slopbro.py`
  (`SLOPBRO_PAGE_URL` env override; diff saved at `docs/slopbro-tunnel.patch`)
  makes SlopBro hand the tunnel URL to the TV. Request tracking still works.
  End-to-end verified locally: tunnel fetch of `index.html` (text/html) and
  `autoroot.sh` served and tracked.
- Alternatives (if preferred): (a) Windows host `netsh interface portproxy`
  forward 8080 → VM, then run slopbro `--local-ip <host-LAN-IP>`; (b) bridge
  the VM's Hyper-V adapter to the LAN (requires VM reboot).

## Key links

- Compatibility checker: https://cani.rootmy.tv
- Brick warning: https://rootmy.tv/warning
- webosbrew rooting guide: https://www.webosbrew.org/rooting/
- OpenLGTV Discord: https://discord.gg/xWqRVEm
- HBC README: https://github.com/webosbrew/webos-homebrew-channel
- SlopBro: https://github.com/throwaway96/slopbro
- Glasshouse docs: https://rorygallagher2024.github.io/glasshouse/
- Glasshouse TV changes table: `tools/glasshouse/docs/TV-CHANGES.md`
- Glasshouse uninstall: `tools/glasshouse/docs/managing.md`

## Staged artifact hashes

See `staging/ipk/SHA256SUMS`. Both IPKs verified against their release
manifests at staging time.
