#!/usr/bin/env bash
#
# root-tv.sh — preflight checks + SlopBro invocation for the C1.
#
# Usage: root-tv.sh <tv-ip> [--tunnel] [extra slopbro.py flags]
#
# --tunnel: this machine is a Hyper-V VM behind NAT; the TV cannot reach it
#           directly. With --tunnel, a cloudflared quick tunnel is started and
#           the TV fetches the exploit page through a public HTTPS URL that
#           forwards to the local slopbro server (request tracking still works).
#           Without it, slopbro uses the normal LAN path (only useful if this
#           machine gets a real 192.168.1.x address, e.g. after bridging).
#
set -euo pipefail

TV_IP="${1:-}"
if [[ -z "$TV_IP" ]]; then
    echo "usage: $0 <tv-ip> [--tunnel] [--curl-insecure] ..." >&2
    exit 2
fi
shift

TUNNEL=0
EXTRA=()
for a in "$@"; do
    case "$a" in
        --tunnel) TUNNEL=1 ;;
        *)        EXTRA+=("$a") ;;
    esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SLOPBRO_DIR="${SCRIPT_DIR}/../tools/slopbro"
CLOUDFLARED="${SCRIPT_DIR}/../tools/tunnel/cloudflared"

fail() { echo "FAIL: $*" >&2; exit 1; }

command -v python3 >/dev/null || fail "python3 not found"
[[ -f "${SLOPBRO_DIR}/slopbro.py" ]] || fail "slopbro.py not found at ${SLOPBRO_DIR}"

echo "[*] Preflight"
ping -c 2 -W 2 "$TV_IP" >/dev/null || fail "TV not responding to ping at $TV_IP"
echo "    ping OK"

port_open() {
    if command -v nc >/dev/null; then
        nc -z -w 3 "$TV_IP" "$1" 2>/dev/null
    else
        timeout 3 bash -c "exec 3<>/dev/tcp/$TV_IP/$1" 2>/dev/null
    fi
}
port_open 3001 || fail "port 3001 (SSAP) not reachable — is the TV on and on the same LAN?"
echo "    SSAP 3001 OK"

CF_PID=""
cleanup() {
    if [[ -n "$CF_PID" ]]; then
        kill "$CF_PID" 2>/dev/null || true
        echo "[*] tunnel stopped"
    fi
}
trap cleanup EXIT

if [[ "$TUNNEL" == "1" ]]; then
    [[ -x "$CLOUDFLARED" ]] || fail "cloudflared not found at $CLOUDFLARED"
    CF_LOG="$(mktemp /tmp/slopbro-cf.XXXXXX.log)"
    echo "[*] starting cloudflared quick tunnel -> localhost:8080 (log: $CF_LOG)"
    "$CLOUDFLARED" tunnel --url http://127.0.0.1:8080 --no-autoupdate >"$CF_LOG" 2>&1 &
    CF_PID=$!
    TUNNEL_URL=""
    for _ in $(seq 1 30); do
        TUNNEL_URL="$(grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' "$CF_LOG" | head -1 || true)"
        [[ -n "$TUNNEL_URL" ]] && break
        sleep 1
    done
    [[ -n "$TUNNEL_URL" ]] || { cat "$CF_LOG"; fail "no tunnel URL after 30s"; }
    export SLOPBRO_PAGE_URL="$TUNNEL_URL"
    echo "    tunnel ready: $TUNNEL_URL"
fi

echo
echo "[*] Reminder before continuing:"
echo "    - Quick Start+ must be OFF (Settings > General > Devices > TV Management)"
echo "    - Firmware should still be 03.53.45; decline update prompts"
echo "    - Accept the pairing prompt on the TV when it appears"
echo
read -r -p "Continue? [y/N] " ans
[[ "$ans" == "y" || "$ans" == "Y" ]] || { echo "aborted"; exit 1; }

cd "$SLOPBRO_DIR"
echo "[*] Running: python3 slopbro.py --debug --webos-version 6 $TV_IP ${EXTRA[*]:-}"
python3 slopbro.py --debug --webos-version 6 "$TV_IP" ${EXTRA[@]+"${EXTRA[@]}"}
