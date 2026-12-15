# RUNBOOK — Rooting day, step by step

TV: LG **OLED77C1PUB** (77" C1, 2021, US), webOS `6.5.3-47 (kisscurl-koli)`,
firmware 03.53.45, OTAID `HE_DTV_W21O_AFABATAA`. Exploit: SlopBro.
Everything here runs from `/root/lgtv`. Replace `<tv-ip>` and `<pc-ip>`.

---

## 0. Preflight

```bash
# TV reachable?
ping -c 2 <tv-ip>

# SSAP port open? (SlopBro pairs over this)
nc -z -w 3 <tv-ip> 3001 && echo SSAP-OK

# python present?
python3 --version
```

TV side:
- Settings → General → Devices → TV Management → **Quick Start+ OFF**.
- Note the model + software version (should read 03.53.45).
- Decline any update prompts.

---

## 1. Run SlopBro

**Network reality:** this machine is a NAT'd Hyper-V VM; the TV cannot fetch
from it directly. Use the wrapper with `--tunnel` (starts a cloudflared quick
tunnel and points SlopBro's page URL at it via the `SLOPBRO_PAGE_URL` patch):

```bash
/root/lgtv/scripts/root-tv.sh 192.168.1.184 --tunnel
```

Manual equivalent:

```bash
# terminal 1: tunnel (note the printed https://*.trycloudflare.com URL)
/root/lgtv/tools/tunnel/cloudflared tunnel --url http://127.0.0.1:8080 --no-autoupdate

# terminal 2:
cd /root/lgtv/tools/slopbro
export SLOPBRO_PAGE_URL='https://<the-tunnel-url>'
python3 slopbro.py --debug --webos-version 6 192.168.1.184
```

(Direct mode — no tunnel — only works if this VM gets a real `192.168.1.x`
address, e.g. after bridging the Hyper-V adapter or with a host portproxy.)

What you should see:
- Log: `connecting to wss://192.168.1.184:3001` → `registered` → `confirmed
  app is installed` → `launching ...` → all 4 tracked files served
  (`index.html`, `autoroot.sh`, `package.json`, `main.js`). The requests will
  show as coming from `127.0.0.1` (cloudflared forwards locally) — that's
  expected.
- TV: pairing prompt → accept it.
- TV: "Rooting complete" alert/toast (with `--debug` you also see status on
  screen).
- Then a reboot may be needed for Homebrew Channel to appear (QS+ off!).

## 2. Verify + harden (after HBC appears)

On the TV: HBC → Settings → Root status = **ok**.

Enable SSH in HBC settings, then from the PC:

```bash
mkdir -p /root/lgtv/staging/keys
ssh-keygen -t ed25519 -f /root/lgtv/staging/keys/lgtv_ed25519 -C "lgtv-root"
# (if dropbear rejects ed25519, fall back: ssh-keygen -t rsa -b 4096 ...)

# First login uses the default password: alpine
ssh -o StrictHostKeyChecking=accept-new root@<tv-ip> \
  'mkdir -p /home/root/.ssh && chmod 700 /home/root/.ssh'

cat /root/lgtv/staging/keys/lgtv_ed25519.pub | ssh root@<tv-ip> \
  'cat >> /home/root/.ssh/authorized_keys && chmod 600 /home/root/.ssh/authorized_keys'

# Key-only login now:
ssh -i /root/lgtv/staging/keys/lgtv_ed25519 root@<tv-ip> 'id && uname -a'
```

In HBC settings:
- Disable **telnet** (failsafe telnet still auto-opens if boot crashes).
- Enable **Block system updates**.

Reboot test:

```bash
ssh -i /root/lgtv/staging/keys/lgtv_ed25519 root@<tv-ip> 'reboot'
# wait for TV to come back, then:
ssh -i /root/lgtv/staging/keys/lgtv_ed25519 root@<tv-ip> 'id'
```

## 3. Install Glasshouse

Preferred: HBC app browser → Glasshouse → Install (self-updates via HBC).

Alternative (deploy.sh):

```bash
cd /root/lgtv/tools/glasshouse/server
./deploy.sh <tv-ip> --app
```

Then open `http://<tv-ip>:8080/` from the PC. On the TV, open Glasshouse once
to run its setup. Keep it LAN-only; optionally set a token in Settings.

## 4. Post-install sanity

```bash
ssh -i /root/lgtv/staging/keys/lgtv_ed25519 root@<tv-ip> \
  '/var/lib/tvweb/tvwebctl status'
```

- [ ] Dashboard loads from PC.
- [ ] TV home screen has no ads, no LG promotional row.
- [ ] TV apps launch normally (YouTube, Netflix, HDMI inputs).
- [ ] Reboot once more; everything survives.

---

## Troubleshooting (known issues from SlopBro's tracker)

| Symptom | Cause / fix |
|---|---|
| `could not connect to TV: timed out` | TV unreachable on 3001. Check IP, same subnet, retry. |
| Pairing fine, but "waiting for all tracked files" forever; TV never fetches the page | PC firewall blocking port 8080 inbound, or AP isolation. Open 8080; try `--local-ip <pc-ip>`. Last resort: serve via HTTPS tunnel (one report showed the app context refusing plain HTTP). |
| Overlay app launches but never loads URL | Try a different webOS version flag (`--webos-version 6`); one report got the page loaded via `com.webos.app.voiceweb` instead. |
| Rooting complete but no HBC after reboot | Quick Start+ was on. Turn it off, reboot. |
| Download of HBC IPK fails on TV | TV can't reach GitHub. Offline fallback: copy `staging/ipk/org.webosbrew.hbchannel_0.7.3_all.ipk` into `tools/slopbro/wwwroot/hbchannel.ipk` and add `"hbchannel.ipk"` to `SERVICE_FILES` in `slopbro.py` (line ~63) so the TV downloads it from the PC instead. |
| TV date wrong → IPK install errors | Re-run with `--curl-insecure`, or fix TV clock (Settings → time) and retry. |
| Overlay app: "couldn't resolve the address" for the tunnel URL | Quick-tunnel DNS race / transient TV DNS. Pre-verify `dig @192.168.1.1 <tunnel-host>` before launching slopbro, then re-run. (Hit once on 2026-10-27; succeeded on retry.) |
| HBC says reboot needed for the SSH toggle; port 22 still closed after "reboot" | The remote power button may only toggle standby (no boot). Do a real power cycle — hold power ~10s or unplug 30s — and watch for the LG boot logo. |
| Glasshouse not in the HBC app catalog | Install via `tools/glasshouse/server/deploy.sh <tv-ip> --app` over SSH (needs `staging/keys/lgtv_ed25519` added to ssh-agent; deploy.sh uses default identities). |
| Nothing works, TV boots fine | TV untouched; stop and ask on OpenLGTV Discord with the logs. |

Logs to keep: `slopbro.log` on the TV (`/tmp/slopbro.log`), `autoroot.log`
(same dir), console output of slopbro.py. Copy them into `staging/logs/` for
the record.
