#!/bin/bash
# Screenshots of the app running on the demo week, one per screen and theme, for
# checking how it looks without opening Xcode. CI runs it after building; on a Mac:
#
#   xcodebuild -project Hatchery.xcodeproj -scheme Hatchery \
#     -destination 'generic/platform=iOS Simulator' -derivedDataPath build \
#     CODE_SIGNING_ALLOWED=NO build
#   scripts/screenshots.sh <simulator udid> [out dir]
#
# The demo is in memory and debug-only (see Hatchery/Model/Demo.swift), so nothing it
# shows is saved anywhere.

set -euo pipefail

UDID="$1"
OUT="${2:-screenshots}"
APP="build/Build/Products/Debug-iphonesimulator/Hatchery.app"
BUNDLE="io.github.dh4618.hatchery"
mkdir -p "$OUT"

xcrun simctl install "$UDID" "$APP"
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 \
  --cellularBars 4 --wifiBars 3 || true

shot() {
  local name="$1"; shift
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl launch --stdout="$OUT/$name.log" --stderr="$OUT/$name.log" "$UDID" "$BUNDLE" -demo 1 "$@" >/dev/null
  sleep 5
  if ! xcrun simctl spawn "$UDID" launchctl list | grep -q "$BUNDLE"; then
    echo "::warning::$name: the app is not running — it may have crashed"
  fi
  xcrun simctl io "$UDID" screenshot "$OUT/$name.png" >/dev/null
  echo "took $name"
}

shot day
shot day-zh -language zh-CN
shot day-dracula -theme dracula
shot day-wa-iro -theme wa-iro
shot day-swiss -theme swiss
shot pet -tab pet
shot pet-dracula -tab pet -theme dracula
shot store -tab store
shot progress -tab progress
shot settings -settings 1
shot goal -goal g-fitness
shot form -form add

xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
