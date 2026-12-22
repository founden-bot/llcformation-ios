#!/bin/bash
# XcodeGen's own ready-made copy, for Apple silicon and Intel alike: Homebrew has none for Intel Macs and builds it for many minutes.
set -euo pipefail
V=2.49.1; SUM=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
D=${RUNNER_TEMP:-/tmp}/xcodegen-$V; mkdir -p "$D"
curl -sfL -o "$D/x.zip" "https://github.com/yonaskolb/XcodeGen/releases/download/$V/xcodegen.zip"
echo "$SUM  $D/x.zip" | shasum -a 256 -c -
unzip -qo "$D/x.zip" -d "$D"
echo "$D/xcodegen/bin" >> "$GITHUB_PATH"
