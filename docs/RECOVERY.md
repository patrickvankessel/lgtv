# RECOVERY — what to do when something breaks

Read this before rooting day. Print it if you like.

## The three damage tiers

**Tier 1 — boot weirdness** (bad startup script, config mistake).
- SSH/telnet root shell still works → fix the file, reboot.
- Or Homebrew Channel failsafe auto-trips (see below).

**Tier 2 — userland mess** (broken settings, app chaos).
- Factory reset: Settings → General → Reset to Initial Settings.
- Caveats: may or may not remove root. If root is lost on patched firmware,
  you may never re-root. And if anything on the TV was `chattr`-flagged,
  factory reset won't clear it (webOS rm -rf's user partitions).

**Tier 3 — real brick** (won't boot at all).
- Only caused by writing read-only system partitions (kernel/rootfs/TVSERVICE).
- Recovery = open the TV, reprogram the storage chip, or mainboard swap.
- Ask OpenLGTV Discord first: https://discord.gg/xWqRVEm
- No software tool (SlopBro, HBC, Glasshouse) can fix this.

## The never-rules (each one is a Tier 3 trigger)

1. Never write kernel, rootfs, TVSERVICE or any read-only partition.
2. Never run `chattr` on the TV (can permanently lose shell access even
   through factory reset).
3. Never install LG's Developer Mode app while rooted (can wipe apps / break
   dev mode; may force a factory reset).
4. Never expose the TV (or port 8080) to the internet. Telnet has no password.
5. Never update firmware once rooted.

## Homebrew Channel failsafe (automatic)

- HBC's boot script sets a flag at boot start and clears it when boot
  completes. If the TV reboots/crashes mid-startup, the **next boot opens an
  emergency telnet shell** (port 23) and shows "Failsafe mode!" — all root
  customizations are skipped for that boot.
- Fix: telnet in (`telnet <tv-ip>`), fix/delete the offending script (look in
  `/var/lib/webosbrew/init.d/`), then remove the flag and reboot:
  `rm -f /var/luna/preferences/webosbrew_failsafe && reboot`
- HBC then offers a "Reboot now" alert — accept or reboot manually.

## Root access details

- SSH: `ssh root@<tv-ip>` (port 22). Password `alpine` until
  `/home/root/.ssh/authorized_keys` exists; then key-only.
- Telnet (if enabled): port 23, no password. Keep disabled outside emergencies.
- Project key (once generated): `staging/keys/lgtv_ed25519`.

## Uninstall ladder (newest → oldest)

1. **Glasshouse**: uninstall via HBC (auto-restores LG Home), or for deploy.sh
   installs:
   ```bash
   ssh root@<tv-ip> '/var/lib/tvweb/tvwebctl restore-home'
   ssh root@<tv-ip> '/var/lib/tvweb/tvwebctl restore-keys'
   ssh root@<tv-ip> '/var/lib/tvweb/tvwebctl restore-glasshouse-home'
   ssh root@<tv-ip> '/var/lib/tvweb/tvwebctl stop'
   ssh root@<tv-ip> 'rm -rf /var/lib/tvweb /media/developer/temp/glasshouse-install'
   ssh root@<tv-ip> 'rm -f /var/lib/webosbrew/init.d/50-tvweb* /var/lib/webosbrew/init.d/20-tvweb-services /var/lib/webosbrew/init.d/20-services.sh'
   ```
2. **Homebrew Channel**: uninstall the app from the TV. Startup hooks in
   `/var/lib/webosbrew/init.d/` stop mattering; remove `/var/lib/webosbrew` to
   be thorough. Reboot. Root elevation leftovers are inert.
3. **Full un-root**: not officially documented as one command. Options:
   remove HBC + hooks + `start-devmode.sh` hook, then reboot; or factory reset
   (risk: lose re-rootability). Ask Discord before attempting on this TV.
4. Most runtime mods (bind mounts, stopped services, firewall rules) die at
   the first reboot after uninstalling. Permanent-only items: uninstalled
   apps, SSH authorized_keys, OLED burn-in-protection toggles, configd
   "changed setting" residue.

## If the exploit run fails midway

- Nothing persistent happens until HBC's autoroot completes. Reboot the TV
  and retry, or stop. TV stays stock.

## When asking for help (Discord)

Attach:
- Model, OTAID (`/var/run/nyx/device_info.json` or `nyx-cmd DeviceInfo query
  hardware_id` once rooted), firmware version.
- `slopbro.log` (on TV: `/tmp/slopbro.log`), `autoroot.log`.
- Exact command used + last screen state.
- What was changed last (Glasshouse feature, HBC setting, etc.).

Copy logs into `staging/logs/` locally before rebooting (tmp is volatile).
