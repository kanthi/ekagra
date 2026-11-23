#!/bin/sh
# Builds Ekagra and wraps it as build/Ekagra.app: a universal (Apple silicon + Intel) menu-bar app for
# macOS 14 and later, with the App Sandbox, the Hardened Runtime and a privacy manifest.
# This only builds. It never launches the app: Ekagra is run and tested inside a macOS VM (scripts/tart).
#
#   bundle.sh                       ad-hoc signed, sandbox only (local and VM testing; iCloud sync off)
#   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" \
#   PROFILE=path/to/Ekagra.provisionprofile bundle.sh
#                                   Developer ID signed with the iCloud entitlements, ready for notarize.sh
#
# VERSION (default 0.1.0) and BUILD (default 1) set the bundle versions.
set -e
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
BUILD="${BUILD:-1}"
MIN_OS=14.0

swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Ekagra"
APP=build/Ekagra.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# SwiftPM records the deployment target as the SDK version. macOS 26+ decides on the new design (Liquid
# Glass controls, menus, toolbars) by the linked SDK, so stamp the SDK the app was really built with.
SDK="$(xcrun --sdk macosx --show-sdk-version)"
vtool -set-build-version macos "$MIN_OS" "$SDK" -replace -output "$APP/Contents/MacOS/Ekagra" "$BIN"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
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
<key>CFBundleURLTypes</key><array><dict>
  <key>CFBundleURLName</key><string>com.king.ekagra</string>
  <key>CFBundleURLSchemes</key><array><string>ekagra</string></array>
</dict></array>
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
