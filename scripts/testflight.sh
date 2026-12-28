#!/bin/bash
# Sends the app to TestFlight, in two steps, for .github/workflows/testflight.yml:
#
#     scripts/testflight.sh archive    builds the app for the App Store; needs no Apple account
#     scripts/testflight.sh upload     signs that build and uploads it
#
# The upload reads ASC_KEY_P8 (the text of the App Store Connect API key), ASC_KEY_ID,
# ASC_ISSUER_ID and APPLE_TEAM_ID from the environment.
#
# Signing happens only at the upload, with the distribution certificate Apple keeps for the
# team. Signing the archive as well would make a new development certificate on every run,
# since each run is a new Mac, until Apple allowed no more.
set -euo pipefail
cd "$(dirname "$0")/.."

ARCHIVE=build/Hatchery.xcarchive
APP=$ARCHIVE/Products/Applications/Hatchery.app

case "${1:-}" in
archive)
  # The day and the time (UTC): always higher than the last one, and says when it was made.
  BUILD=$(date -u +%y%m%d).$((10#$(date -u +%H%M)))
  rm -rf "$ARCHIVE"
  xcodebuild -quiet -project Hatchery.xcodeproj -scheme Hatchery -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath build -archivePath "$ARCHIVE" \
    CURRENT_PROJECT_VERSION="$BUILD" CODE_SIGNING_ALLOWED=NO archive
  # What the app is allowed to do (Sign in with Apple) is part of a signature, and the upload
  # keeps what it finds there: so a signature that is nobody's, holding just that. Through
  # plutil, since codesign can't read a file with comments in it.
  mkdir -p build
  plutil -convert xml1 -o build/entitlements.plist Config/Hatchery.entitlements
  if [ -d "$APP/Frameworks" ]; then
    find "$APP/Frameworks" -maxdepth 1 -mindepth 1 -exec codesign --force --sign - {} \;
  fi
  codesign --force --sign - --entitlements build/entitlements.plist "$APP"
  codesign -d --entitlements - --xml "$APP" 2>/dev/null | grep -q com.apple.developer.applesignin
  test -f "$APP/PrivacyInfo.xcprivacy"
  echo "Built $(plutil -extract CFBundleShortVersionString raw "$APP/Info.plist") ($(plutil -extract CFBundleVersion raw "$APP/Info.plist"))"
  ;;
upload)
  : "${ASC_KEY_P8:?}" "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}" "${APPLE_TEAM_ID:?}"
  # Without it the app still runs, but nobody could sign in: not something to send out.
  test -f "$APP/GoogleService-Info.plist" || { echo "The build has no GoogleService-Info.plist"; exit 1; }
  WORK=$(mktemp -d)
  trap 'rm -rf "$WORK"' EXIT
  (umask 077; printf '%s\n' "$ASC_KEY_P8" > "$WORK/key.p8")
  cat > "$WORK/options.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>upload</string>
	<key>signingStyle</key><string>automatic</string>
	<key>teamID</key><string>$APPLE_TEAM_ID</string>
	<key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST
  xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$WORK/export" \
    -exportOptionsPlist "$WORK/options.plist" -allowProvisioningUpdates \
    -authenticationKeyPath "$WORK/key.p8" -authenticationKeyID "$ASC_KEY_ID" \
    -authenticationKeyIssuerID "$ASC_ISSUER_ID"
  ;;
*)
  echo "usage: scripts/testflight.sh archive|upload"; exit 2 ;;
esac
