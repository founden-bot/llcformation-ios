#!/bin/bash
# App Store screenshots from the iPhone simulator (6.9" Pro Max, 1320 x 2868): screenshots.sh <app> [language...]
set -euo pipefail
APP=$1; shift
[ $# -gt 0 ] || set -- $(ls store/words | sed 's/\.json$//')
mkdir -p build/screenshots
DEVICE=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
d=json.load(sys.stdin)["devices"]
c=[x for rt,xs in d.items() if "iOS" in rt for x in xs if "Pro Max" in x["name"]]
c.sort(key=lambda x:x["name"])
print(c[-1]["udid"])')
echo "Simulator $DEVICE"
xcrun simctl boot "$DEVICE" || true
xcrun simctl bootstatus "$DEVICE" -b
xcrun simctl status_bar "$DEVICE" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
xcrun simctl install "$DEVICE" "$APP"
# The country whose way of writing dates the pictures show for a language.
place() { case $1 in en) echo en_US;; es) echo es_MX;; pt) echo pt_BR;; uk) echo uk_UA;; ar) echo ar_AE;; ur) echo ur_PK;; hi) echo hi_IN;; bn) echo bn_BD;; zh) echo zh_CN;; ja) echo ja_JP;; ko) echo ko_KR;; vi) echo vi_VN;; *) echo "$1_$(echo "$1" | tr a-z A-Z)";; esac; }
# The app writes a file once the screen it was asked for is drawn. Then two pictures in a row must be alike, and neither nearly empty.
shot() {
  local out=build/screenshots/$1.png; shift
  local home; home=$(xcrun simctl get_app_container "$DEVICE" cc.llcformation.app data); rm -f "$home/Documents/ready"
  xcrun simctl launch --terminate-running-process "$DEVICE" cc.llcformation.app -shoot "$@" > /dev/null
  for _ in $(seq 1 "${PATIENCE:-150}"); do [ -e "$home/Documents/ready" ] && break; sleep 1; done
  echo "$(date -u +%H:%M:%S) $out"
  [ -e "$home/Documents/ready" ] || { echo "::error::$out: the screen was never ready"; exit 1; }
  local size=0 last=-1
  for _ in $(seq 1 20); do
    xcrun simctl io "$DEVICE" screenshot "$out" 2> /dev/null; size=$(stat -f %z "$out")
    [ "$size" -gt 150000 ] && [ "$size" = "$last" ] && return 0
    last=$size; sleep 1
  done
  echo "::error::$out: the screen never settled ($size bytes)"; exit 1
}
# The first launches are slow, and fetch the services' logos for the ones after them.
PATIENCE=480 shot warmup -state WY -services; PATIENCE=480 shot warmup -state DE -service; sleep 6; rm build/screenshots/warmup.png
for lang in "$@"; do
  mkdir -p "build/screenshots/$lang"; apple=$lang; [ "$lang" = zh ] && apple=zh-Hans
  words=(-AppleLanguages "($apple)" -AppleLocale "$(place "$lang")")
  shot "$lang/01-cost" -state WY "${words[@]}"
  shot "$lang/02-services" -state WY -services "${words[@]}"
  shot "$lang/03-bill" -state DE -service "${words[@]}"
  shot "$lang/04-compare" -tab compare "${words[@]}"
  shot "$lang/05-deadlines" -tab deadlines -demoCompany "${words[@]}"
  echo "$lang $(date -u +%H:%M:%S) $(stat -f %z build/screenshots/$lang/*.png | tr '\n' ' ')"
done
