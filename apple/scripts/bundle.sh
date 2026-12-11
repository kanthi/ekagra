#!/bin/sh
# Builds Ekagra and wraps it as build/Ekagra.app: an Apple silicon (arm64) menu-bar app for
# macOS 14 and later, with the App Sandbox, the Hardened Runtime and a privacy manifest.
# Set UNIVERSAL=1 to also include an x86_64 slice.
# This only builds. It never launches the app: Ekagra is run and tested inside a macOS VM (scripts/tart).
#
#   bundle.sh                       arm64, ad-hoc signed, sandbox only (local and VM testing; iCloud sync off)
#   UNIVERSAL=1 bundle.sh           universal (arm64 + x86_64) build
#   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" \
#   PROFILE=path/to/Ekagra.provisionprofile bundle.sh
#                                   Developer ID signed with the iCloud entitlements, ready for notarize.sh
#
# VERSION (default from ../VERSION, currently 0.2.2) and BUILD (default 11) set the bundle versions.
# ENABLE_TEST_HOOKS=1 (for VM test builds only, refused with SIGN_IDENTITY) compiles in the ekagra://
# test hooks and registers the URL scheme in Info.plist.
set -e
cd "$(dirname "$0")/.."
DEFAULT_VERSION="$(tr -d '[:space:]' < ../VERSION 2>/dev/null || echo 0.2.2)"
VERSION="${VERSION:-$DEFAULT_VERSION}"
BUILD="${BUILD:-11}"
MIN_OS=14.0

case "$VERSION" in *[!0-9A-Za-z._-]*|"") echo "Invalid VERSION: $VERSION" >&2; exit 1 ;; esac
case "$BUILD" in *[!0-9A-Za-z._-]*|"") echo "Invalid BUILD: $BUILD" >&2; exit 1 ;; esac

if [ "${UNIVERSAL:-0}" = "1" ]; then
  ARCH_FLAGS="--arch arm64 --arch x86_64"
else
  ARCH_FLAGS="--arch arm64"
fi

if [ "${ENABLE_TEST_HOOKS:-0}" = "1" ]; then
  if [ -n "$SIGN_IDENTITY" ]; then
    echo "Refusing: ENABLE_TEST_HOOKS=1 cannot be combined with SIGN_IDENTITY" >&2
    exit 1
  fi
  # shellcheck disable=SC2086
  swift build -c release $ARCH_FLAGS -Xswiftc -DEKAGRA_TEST_HOOKS
  # shellcheck disable=SC2086
  BIN="$(swift build -c release $ARCH_FLAGS -Xswiftc -DEKAGRA_TEST_HOOKS --show-bin-path)/Ekagra"
  URL_TYPES='<key>CFBundleURLTypes</key><array><dict>
  <key>CFBundleURLName</key><string>com.king.ekagra</string>
  <key>CFBundleURLSchemes</key><array><string>ekagra</string></array>
</dict></array>'
else
  # shellcheck disable=SC2086
  swift build -c release $ARCH_FLAGS
  # shellcheck disable=SC2086
  BIN="$(swift build -c release $ARCH_FLAGS --show-bin-path)/Ekagra"
  URL_TYPES=""
fi
APP=build/Ekagra.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# SwiftPM records the deployment target as the SDK version. macOS 26+ decides on the new design (Liquid
# Glass controls, menus, toolbars) by the linked SDK, so stamp the SDK the app was really built with.
SDK="$(xcrun --sdk macosx --show-sdk-version)"
vtool -set-build-version macos "$MIN_OS" "$SDK" -replace -output "$APP/Contents/MacOS/Ekagra" "$BIN"
# App icon. Resources/AppIcon.icon is the Icon Composer file (Liquid Glass layers with default, dark, clear
# and tinted appearances; regenerate with ../design/tools/make_icon_composer.py). actool (Xcode 26+) compiles
# it into Assets.car, which also carries the flat 16-1024 px images macOS 14-15 show, plus AppIcon.icns.
# An older actool can't read .icon files, so the flat Resources/AppIcon.icns is used instead.
ICON_NAME=""
# actool resolves relative paths against another folder, so pass absolute ones.
if xcrun actool "$PWD/Resources/AppIcon.icon" --compile "$PWD/$APP/Contents/Resources" --platform macosx \
     --minimum-deployment-target "$MIN_OS" --app-icon AppIcon --output-partial-info-plist "$PWD/build/AppIcon-partial.plist" \
     --errors --warnings >build/actool.log 2>&1 && [ -f "$APP/Contents/Resources/Assets.car" ]; then
  ICON_NAME="<key>CFBundleIconName</key><string>AppIcon</string>"
else
  echo "actool could not compile Resources/AppIcon.icon (needs Xcode 26+; see build/actool.log). Using the flat AppIcon.icns."
  rm -f "$APP/Contents/Resources/Assets.car"
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi
cp Resources/PrivacyInfo.xcprivacy "$APP/Contents/Resources/PrivacyInfo.xcprivacy"
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleIdentifier</key><string>com.king.ekagra</string>
<key>CFBundleName</key><string>Ekagra</string>
<key>CFBundleDisplayName</key><string>Ekagra</string>
<key>CFBundleExecutable</key><string>Ekagra</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
$ICON_NAME
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$BUILD</string>
<key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
<key>LSMinimumSystemVersion</key><string>$MIN_OS</string>
<key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
<key>LSUIElement</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSSupportsAutomaticGraphicsSwitching</key><true/>
<key>ITSAppUsesNonExemptEncryption</key><false/>
<key>NSCalendarsWriteOnlyAccessUsageDescription</key><string>Ekagra logs completed focus intervals to a dedicated "Ekagra" calendar when Calendar logging is enabled in Settings.</string>
$URL_TYPES
<key>NSHumanReadableCopyright</key><string>© 2026 Ekagra. Your focus history stays on your Macs.</string>
</dict></plist>
P
plutil -lint -s "$APP/Contents/Info.plist" Resources/PrivacyInfo.xcprivacy

if [ -n "$SIGN_IDENTITY" ]; then
  [ -n "$PROFILE" ] || { echo "PROFILE (a Developer ID provisioning profile with iCloud) is required with SIGN_IDENTITY"; exit 1; }
  cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
  codesign --force --options runtime --timestamp --entitlements Resources/Ekagra-Distribution.entitlements \
    --sign "$SIGN_IDENTITY" "$APP"
else
  codesign --force --options runtime --entitlements Resources/Ekagra.entitlements --sign - "$APP"
fi
codesign --verify --strict --deep "$APP"
echo "Built $APP ($VERSION ($BUILD), $(lipo -archs "$APP/Contents/MacOS/Ekagra"), macOS $MIN_OS+)"
