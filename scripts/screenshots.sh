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
# shows is saved anywhere. If the app will not start, what it and the system said about
# it is written next to the pictures, in why.txt.

set -uo pipefail

UDID="$1"
OUT="${2:-screenshots}"
mkdir -p "$OUT"
# Absolute: the app's output is written by the simulator's launchd, which resolves a
# relative path against its own root — a read-only file system — and then will not
# start the app at all.
OUT="$(cd "$OUT" && pwd)"
APP="build/Build/Products/Debug-iphonesimulator/Hatchery.app"
BUNDLE="io.github.dh4618.hatchery"
mkdir -p "$OUT"
failed=0

xcrun simctl install "$UDID" "$APP" || { echo "::error::could not install the app"; exit 1; }
# A system app first: the simulator can take a while after booting before it will open
# anything, and this says whether it can at all.
if xcrun simctl launch "$UDID" com.apple.Preferences >/dev/null; then
  sleep 5
  xcrun simctl terminate "$UDID" com.apple.Preferences >/dev/null 2>&1 || true
else
  echo "::warning::the simulator would not open Settings either"
fi
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 \
  --cellularBars 4 --wifiBars 3 >/dev/null 2>&1 || true

why() {
  {
    echo "== $1"
    echo "-- the app bundle"
    ls -la "$APP" "$APP/Frameworks" 2>&1 | head -40
    echo "-- what it links"
    otool -L "$APP/Hatchery" 2>&1 | head -30
    echo "-- the system log"
    xcrun simctl spawn "$UDID" log show --last 3m --style compact \
      --predicate 'process == "Hatchery" OR eventMessage CONTAINS[c] "hatchery"' 2>&1 | tail -120
    echo "-- crash reports"
    for f in $(ls -t ~/Library/Logs/DiagnosticReports/Hatchery* 2>/dev/null | head -2); do
      echo "## $f"; head -120 "$f"
    done
  } >> "$OUT/why.txt"
}

launch() {
  local name="$1"; shift
  for attempt in 1 2 3; do
    xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
    if xcrun simctl launch --stdout="$OUT/$name.log" --stderr="$OUT/$name.log" "$UDID" "$BUNDLE" -demo 1 "$@"; then
      return 0
    fi
    echo "::warning::$name: launch attempt $attempt failed"
    sleep 10
  done
  return 1
}

shot() {
  local name="$1"; shift
  if ! launch "$name" "$@"; then
    echo "::error::$name: the app would not start"
    why "$name"
    failed=1
    return
  fi
  sleep 5
  # Not grep -q: it stops reading at the first match, launchctl dies of the closed
  # pipe, and pipefail reports a running app as stopped.
  if ! xcrun simctl spawn "$UDID" launchctl list 2>/dev/null | grep "$BUNDLE" >/dev/null; then
    echo "::error::$name: the app stopped after starting"
    why "$name"
    failed=1
  fi
  xcrun simctl io "$UDID" screenshot "$OUT/$name.png" >/dev/null 2>&1
  echo "took $name"
}

shot day
# Nothing else will start if the first did not, and each try takes a while.
if [ "$failed" = 1 ]; then cat "$OUT/why.txt" "$OUT/day.log" 2>/dev/null; exit 1; fi
shot day-zh -language zh-CN
shot day-dark -theme dark
shot missions -tab missions
shot missions-zh -tab missions -language zh-CN
shot mission -mission m-hall
shot someday -mission someday
shot plan -plan u-paint
shot plan-day -planDay 1
shot mission-chest -chest 1
shot pet -tab pet
shot pet-dark -tab pet -theme dark
shot pet-garden -tab pet -rooms 1
shot pet-garden-night -tab pet -rooms 1 -theme dark
shot pet-collection -tab pet -rooms 1 -collection 1
shot pet-boxes -tab pet -theme dark -boxes 1
shot pet-hint -tab pet -rooms 1 -collection 1 -hint 1
shot pet-hint-dark -tab pet -rooms 1 -collection 1 -hint 1 -theme dark
shot album -tab pet -album 1
shot album-dark -tab pet -album 1 -theme dark
shot unbox-bag -tab pet -unbox bag
shot unbox -tab pet -unbox 1
shot hatch-no-room -tab pet -rooms 1 -noRoom 1
shot pet-new-item -tab pet -rooms 1 -unseen item
shot pet-new-room -tab pet -rooms 1 -unseen room
shot store-new -tab store -rooms 1 -unseen item
shot undo -undo 1
shot undo-live -undo live
shot pet-moved -tab pet -crowded 1
shot store -tab store
shot progress -tab progress -chestOpened 1
shot progress-dark -tab progress -chestOpened 1 -theme dark
shot progress-month -tab progress -chestOpened 1 -progress month
shot progress-month-dark -tab progress -chestOpened 1 -progress month -theme dark
shot progress-month-zh -tab progress -chestOpened 1 -progress month -language zh-CN
shot settings -settings 1
shot category -goal g-home
# The keyboard shows a one-time "slide to type" tip over the first screen that opens it;
# settings did not stop it, so a throwaway screen with a keyboard takes it first.
shot keyboard-tip -form add
rm -f "$OUT/keyboard-tip.png" "$OUT/keyboard-tip.log"
shot category-form -categoryForm 1
shot first-day -fresh 1
shot first-gift -fresh 1 -firstStep gift
shot first-box -fresh 1 -firstStep box
shot first-box-pet -fresh 1 -firstStep box -tab pet
shot first-egg -fresh 1 -firstStep egg
shot first-ready -fresh 1 -firstStep ready
shot first-plans -fresh 1 -tab missions
shot form -form add
shot form-repeat -form repeat
shot form-mission -form mission
shot form-monthly -form monthly

xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1 || true
if [ "$failed" = 1 ]; then cat "$OUT/why.txt"; fi
exit "$failed"
