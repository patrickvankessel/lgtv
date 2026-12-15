#!/bin/sh
# Screensaver guard: dismiss + resume target app. Usage: guard-app.sh <appid> [iterations]
APP="$1"
N="${2:-80}"
i=0
while [ "$i" -lt "$N" ]; do
  pw=$(luna-send -n 1 -w 2000 luna://com.webos.service.tvpower/power/getPowerState "{}" </dev/null 2>/dev/null)
  case "$pw" in
    *Screen*)
      luna-send -n 1 -w 2000 luna://com.webos.service.tvpower/power/turnOnScreen "{}" </dev/null >/dev/null 2>&1
      sleep 1
      luna-send -n 1 -w 3000 luna://com.webos.applicationManager/launch "{\"id\":\"$APP\"}" </dev/null >/dev/null 2>&1
      echo "$(date): dismissed+resumed"
    ;;
  esac
  sleep 8
  i=$((i+1))
done
