# TRAFFIC MONITORING — watching what the TV actually talks to (plan, 2026-12-15)

Goal: beyond the sink-trap (which only sees attempts to *already-blocked*
domains), observe the TV's full outbound behaviour: unlisted domains,
periodic/idle connections, hardcoded-IP candidates, and per-app vs
system-level connection patterns — to grow the blocklist and catch exfil
paths the hosts list misses.

## Constraints

- This VM is Hyper-V NAT'd — it cannot sniff the LAN. The TV is on Wi-Fi —
  no mirror port. So: **observe from the TV itself** (rooted, node available).
- Keep logs on the TV in `/var/lib/webosbrew/logs/` (persistent), pull for
  analysis.

## Tooling to check first (next session)

- `which tcpdump` / `busybox --list | grep -E 'tcpdump|nc|netstat|dnsd'`
- `/proc/net/nf_conntrack` (or `ip_conntrack`) — does the kernel track
  connections? (`cat` it; also `conntrack -L` if the binary exists)
- `nospy-dns-filter.js` + `nospy-dns-filter.sh` in the LG app — they already
  know how to redirect this TV's DNS; read them before building our own.

## Approach 1 — DNS query logger (highest signal for domain discovery)

- A small node DNS server on the TV (127.0.0.1:53): logs every query
  (timestamp, name, requesting pid if resolvable) and forwards upstream.
- Point the TV's resolver at it (connman nameserver; the LG app's DNS filter
  shows the mechanism — `connman_nameservers` is visible in its status).
- Blocked domains never reach it (hosts/NSS catches them first), so it logs
  exactly the *unblocked* resolution attempts — the discovery feed.
- Idle long-run capture (overnight, incl. standby) reveals periodic beacons.

## Approach 2 — connection sampler (IPs + process attribution)

- Poll `/proc/net/tcp{,6}` + `/proc/net/udp{,6}` every ~5-10 s; log
  remote IP:port, state, and owning pid via inode→/proc/*/fd mapping
  (the LG lib's `proc_exe_table` is a template).
- Catches: persistent connections (incl. hardcoded-IP candidates with no
  DNS), MQTT/QUIC endpoints, and re-connection patterns.
- Classify remote IPs offline (reverse DNS / known LG ranges) to separate
  CDNs from suspicious.

## Approach 3 — extend the sink-trap ports

- sink-trap currently listens on 80/443 only. Add common IoT/alt ports
  (1883/8883 MQTT, 5223, 8443, ...) so blocked-domain attempts on
  non-web ports also surface.

## Approach 4 — the app-window diff experiment (user's idea)

- Run the DNS logger + sampler; watch Disney+ 5 min, then Netflix, then idle.
- Unique-per-app domains = app CDNs/APIs (legit). Intersection between
  unrelated apps (and idle) = system-level services → snooping candidates.
- Repeat with the mic button / ad surfaces for the ad/voice daemons.

## Guardrails

- Read-only observation; no new writes outside the log dir.
- Any newly-found suspicious domain/IP: add to a *candidate* list first,
  test impact (streaming apps, voice) before promoting to the blocklist —
  same discipline as the stub bisect.
