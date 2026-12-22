#!/bin/bash
# App Store screenshots from the iPhone simulator (6.9" Pro Max, 1320 x 2868).
set -euo pipefail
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
xcrun simctl install "$DEVICE" build/sim/Build/Products/Release-iphonesimulator/LLCCost.app
shot() { local out=$1; shift; xcrun simctl launch --terminate-running-process "$DEVICE" cc.llcformation.app "$@"; sleep "${PAUSE:-6}"; xcrun simctl io "$DEVICE" screenshot "build/screenshots/$out.png"; }
shot 00-warmup -state WY
rm build/screenshots/00-warmup.png
# Every language the app speaks, each in a folder of its own (store/words holds the list); zh is Apple's zh-Hans.
for file in store/words/*.json; do
  lang=$(basename "$file" .json); mkdir -p "build/screenshots/$lang"; apple=$lang; [ "$lang" = zh ] && apple=zh-Hans
  words=(-AppleLanguages "($apple)")
  shot "$lang/01-cost" -state WY "${words[@]}"
  shot "$lang/02-services" -state WY -services "${words[@]}"
  shot "$lang/03-bill" -state DE -service "${words[@]}"
  shot "$lang/04-compare" -tab compare "${words[@]}"
  shot "$lang/05-deadlines" -tab deadlines -demoCompany "${words[@]}"
done
sips -g pixelWidth -g pixelHeight build/screenshots/en/*.png
