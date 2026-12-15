# TV-INFO — fill this in before rooting day

Everything support channels will ask for. Keep it current.

## Identity

| Field | Value | How to find |
|---|---|---|
| Device name | `[LG] webOS TV OLED77C1PUB` | TV Information |
| Model | `OLED77C1PUB` (77" C1, 2021) | Mute×3, or Settings → TV Information |
| Serial number | `201RMYA25074` | TV Information (also on the back label) |
| Region | US (PUB suffix) | from model suffix |
| webOS version | `6.5.3-47 (kisscurl-koli)` | TV Information |
| Firmware version | `03.53.45` | TV Information ("Software version") |
| OTAID | `HE_DTV_W21O_AFABATAA` (from caniroot model map; verify after root via `cat /var/run/nyx/device_info.json`) | — |
| ESN | `LGTV20211=11003403116` | TV Information |
| VSN | `3A36E797` | TV Information |
| Widevine | `LGTV21CLGE102525305` | TV Information |
| Root date | `2026-10-27` | — |
| Rooted with | SlopBro v0.1.0 | — |

## Network

| Field | Value |
|---|---|
| TV IP (current) | `192.168.1.184` (Wi-Fi; found via LAN scan, confirmed by LG TLS cert on :3001 + "Hello world" on :3000) |
| TV MAC (wired) | `74:E6:B8:2C:99:80` |
| TV MAC (wireless) | `64:CB:E9:2B:95:10` |
| Home LAN | `192.168.1.0/24`, router `192.168.1.1` |
| This VM | Hyper-V guest, NAT'd: `172.26.61.220/20`, gateway `172.26.48.1` — **cannot receive inbound from the TV** |
| Exploit path | cloudflared quick tunnel (`SLOPBRO_PAGE_URL`) → local slopbro server |
| Router blocks in place | `snu.lge.com su.lge.com su-ssl.lge.com snu-dev.lge.com su-dev.lge.com nsu.lge.com` |

## Post-root state

| Item | Value |
|---|---|
| Rooted | 2026-10-27 (SlopBro) |
| HBC version | `0.7.3` |
| SSH key path | `/root/lgtv/staging/keys/lgtv_ed25519` |
| Telnet | disabled (failsafe-only) |
| Block updates | HBC flag + boot hook `99-block-update-domains` (+ hosts); router-level pending |
| Glasshouse | server `0.118.0` (`a1b93a2`) via `deploy.sh`; TV app 1.0.0 |
| Dashboard port | 8080 (LAN only) |
| Custom launcher | `works.partridge.webos-launcher` **v1.0.6** under RAM home takeover (source `tools/webos-launcher`, commit `176b07c`) |

## Change log

| Date | What changed | Result |
|---|---|---|
| 2026-10-27 | Rooted via SlopBro; HBC 0.7.3; SSH key provisioned; telnet off; Glasshouse deployed | verified across reboots |
| 2026-10-27 → 11-02 | Launcher fork + RAM home takeover + watcher/inputhook + TVManufacturer fix + update-domain boot hook | home screen live |
| 2026-11-05 | Blank-home incident (helper boot race) — diagnosed; TV recovered via forced renderer restart | root cause found |
| 2026-11-06 | Launcher v1.0.6 fix deployed (latch removal, refetch, boot-script wait); repo committed `176b07c` | verified on 2 cold boots |
| 2026-12-15 | Launcher fork pushed to `patrickvankessel/webos-launcher`; project container repo `patrickvankessel/lgtv` (fork as submodule) | — |
