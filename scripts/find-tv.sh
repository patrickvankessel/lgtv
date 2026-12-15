#!/usr/bin/env bash
#
# find-tv.sh — locate the LG TV on the home LAN.
#
# The TV is on DHCP; its address can change after router reboots. Signature:
# TCP 3001 open (SSAP) + TCP 3000 answering "Hello world" (LG second screen).
#
# Usage: find-tv.sh [subnet-prefix]   (default: 192.168.1)
#
set -euo pipefail

PREFIX="${1:-192.168.1}"
TMP="$(mktemp -d /tmp/find-tv.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

echo "[*] pinging ${PREFIX}.0/24 ..."
for i in $(seq 1 254); do
    (ping -c1 -W1 "${PREFIX}.${i}" >/dev/null 2>&1 && touch "${TMP}/${i}") &
done
wait 2>/dev/null || true

alive=$(ls "$TMP" | sort -n)
echo "[*] alive: $(echo "$alive" | tr '\n' ' ')"

found=0
for i in $alive; do
    ip="${PREFIX}.${i}"
    if nc -z -w1 "$ip" 3001 2>/dev/null; then
        hello="$(curl -s --max-time 2 "http://${ip}:3000/" 2>/dev/null || true)"
        if [[ "$hello" == *"Hello world"* ]]; then
            echo "[+] TV FOUND: $ip (SSAP 3001 open, LG 'Hello world' on 3000)"
            found=1
        else
            echo "[?] $ip has 3001 open but no LG signature on 3000 — not the TV?"
        fi
    fi
done

[[ "$found" == "1" ]] || { echo "[-] no TV found on ${PREFIX}.0/24"; exit 1; }
