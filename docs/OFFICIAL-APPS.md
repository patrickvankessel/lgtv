# Installing a new official LG app — playbook

**STATUS: SOLVED & VERIFIED (2026-10-27).** The store loads and app updates work.

## The cause (verified)

The LG Content Store (`com.webos.app.discovery`, the "Apps" button) loads its entire
UI from **`<region>.lgrecommends.lgappstv.com/discovery_2021/discovery.html`**
(region prefix from `com.webos.service.sdx`; `us.` on this TV). Life's Good Without
Spying's **dashboard** blocklist (`30-dashboard.txt`) blocked all `lgrecommends` hosts,
so the store's own UI could never load — it showed "Check Network Connection".

## The fix (applied)

The 72 `lgrecommends.lgappstv.com` lines in
`/media/developer/apps/usr/palm/applications/ooo.lew.lifesgoodwithoutspying/init/blocklist.d/30-dashboard.txt`
were commented out (keeping the rest of the dashboard/telemetry blocking intact), then
Life's Good was re-applied:

```sh
F=/media/developer/apps/usr/palm/applications/ooo.lew.lifesgoodwithoutspying/init/blocklist.d/30-dashboard.txt
sed -i "/^[^#].*lgrecommends\.lgappstv\.com$/s/^/# /" "$F"
sh /media/developer/apps/usr/palm/applications/ooo.lew.lifesgoodwithoutspying/init/nospy-apply.sh
```

**Caveat:** a Life's Good app update will restore the stock blocklist — re-run the two
commands above if the store breaks after an update to that app.

**Second unblock that must be re-applied after a Life's Good update (2026-10-28):**
`tags.tiqcdn.com` is commented out in `blocklist.d/80-lgchannels.txt` — the updated
Disney+/Peacock apps need Tealium reachable at boot (blocked → they hang on loading).
Same drill:

```sh
F=/media/developer/apps/usr/palm/applications/ooo.lew.lifesgoodwithoutspying/init/blocklist.d/80-lgchannels.txt
sed -i "/^tags\.tiqcdn\.com$/s/^/# /" "$F"
sh /media/developer/apps/usr/palm/applications/ooo.lew.lifesgoodwithoutspying/init/nospy-apply.sh
```

(Full story: `docs/HANDOFF-DISNEY-PEACOCK.md`.)

## Firmware-update blocking is separate

The blocked update domains (`su.lge.com`, `snu.lge.com`, ...) only carry firmware
updates. Do not touch them. App installs/updates never touch those domains.

## Updating existing apps

Same store: open **Apps** → the store has an update section / update badges; updates
install from there. (Automatic updates are a store setting.)

## If the store breaks again (fallback playbook)

1. Glasshouse dashboard (`http://192.168.1.184:8080`) → ad blocker OFF.
2. Life's Good app → protections OFF → retry → re-enable.
3. If it still fails, unblock candidates one at a time and retry — check
   `/etc/hosts` and Life's Good's `30-dashboard.txt` for the current set:
   `us.lgeapi.com`, `us.emp.lgsmartplatform.com`, `us.ibs.lgappstv.com`,
   `app.lgwebostv.com` / `us.app.lgwebostv.com`.
4. Live-file test (undone by reboot / re-apply):
   `ssh root@<tv> "grep -n lgrecommends /etc/hosts"` — comment the line, retry.
5. Last resort: IPK installs (like webos-launcher) always work over SSH/HBC,
   independent of the store.
