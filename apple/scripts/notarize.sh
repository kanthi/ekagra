#!/bin/sh
# Notarizes and staples a Developer ID build, then zips it for download. Run after a signed bundle.sh.
#   NOTARY_PROFILE=ekagra-notary notarize.sh
# Create the keychain profile once with:
#   xcrun notarytool store-credentials ekagra-notary --apple-id <id> --team-id <TEAMID>
set -e
cd "$(dirname "$0")/.."
APP=build/Ekagra.app
: "${NOTARY_PROFILE:?set NOTARY_PROFILE to a notarytool keychain profile}"
codesign -dv "$APP" 2>&1 | grep -q "Authority=Developer ID Application" || { echo "$APP is not Developer ID signed; run bundle.sh with SIGN_IDENTITY"; exit 1; }
ditto -c -k --keepParent "$APP" build/Ekagra-notarize.zip
xcrun notarytool submit build/Ekagra-notarize.zip --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose=2 "$APP"
ditto -c -k --keepParent "$APP" build/Ekagra.zip
echo "Notarized: build/Ekagra.zip"
