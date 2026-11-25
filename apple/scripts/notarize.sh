#!/bin/sh
# Notarizes and staples a Developer ID build, then zips it for download. Run after a signed bundle.sh.
#   TEAM_ID=YOURTEAMID NOTARY_PROFILE=ekagra-notary notarize.sh
# Create the keychain profile once with:
#   xcrun notarytool store-credentials ekagra-notary --apple-id <id> --team-id <TEAMID>
set -e
cd "$(dirname "$0")/.."
APP=build/Ekagra.app
: "${NOTARY_PROFILE:?set NOTARY_PROFILE to a notarytool keychain profile}"
: "${TEAM_ID:?set TEAM_ID to your 10-character Apple Developer Team ID}"
case "$TEAM_ID" in *[!0-9A-Za-z]*|"") echo "Invalid TEAM_ID: $TEAM_ID" >&2; exit 1 ;; esac
codesign --verify --strict --deep "$APP"
SIG_INFO="$(codesign -dv "$APP" 2>&1)"
printf '%s\n' "$SIG_INFO" | grep -q "Authority=Developer ID Application" || { echo "$APP is not Developer ID signed; run bundle.sh with SIGN_IDENTITY"; exit 1; }
printf '%s\n' "$SIG_INFO" | grep -q "^TeamIdentifier=$TEAM_ID$" || { echo "$APP TeamIdentifier does not match TEAM_ID=$TEAM_ID"; exit 1; }
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
OUT_ZIP="build/Ekagra-${VERSION}.zip"
ditto -c -k --keepParent "$APP" build/Ekagra-notarize.zip
xcrun notarytool submit build/Ekagra-notarize.zip --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose=2 "$APP"
ditto -c -k --keepParent "$APP" "$OUT_ZIP"
echo "Notarized: $OUT_ZIP"
