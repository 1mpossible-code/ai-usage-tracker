#!/usr/bin/env bash
set -euo pipefail

APP_SCHEME="AIUsageTracker"
DERIVED_DATA_PATH="build"
PRODUCTS_PATH="$DERIVED_DATA_PATH/Build/Products/Release"
EXECUTABLE_NAME="AIUsageTrackerApp"
APP_NAME="AIUsageTracker.app"
RESOURCE_BUNDLE_NAME="AIUsageTracker_AIUsageTrackerApp.bundle"
STAGING_APP_PATH="$PRODUCTS_PATH/$APP_NAME"
INSTALL_PATH="/Applications/$APP_NAME"

cd "$(dirname "$0")/.."

echo "==> Building release executable"
xcodebuild \
  -scheme "$APP_SCHEME" \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED_DATA_PATH"

EXECUTABLE_PATH="$PRODUCTS_PATH/$EXECUTABLE_NAME"
RESOURCE_BUNDLE_PATH="$PRODUCTS_PATH/$RESOURCE_BUNDLE_NAME"

if [[ ! -f "$EXECUTABLE_PATH" ]]; then
  echo "Build succeeded, but executable not found at: $EXECUTABLE_PATH" >&2
  exit 1
fi

if [[ ! -d "$RESOURCE_BUNDLE_PATH" ]]; then
  echo "Build succeeded, but resource bundle not found at: $RESOURCE_BUNDLE_PATH" >&2
  exit 1
fi

echo "==> Creating app bundle wrapper"
rm -rf "$STAGING_APP_PATH"
mkdir -p "$STAGING_APP_PATH/Contents/MacOS"
mkdir -p "$STAGING_APP_PATH/Contents/Resources"

cp "$EXECUTABLE_PATH" "$STAGING_APP_PATH/Contents/MacOS/$EXECUTABLE_NAME"
cp -R "$RESOURCE_BUNDLE_PATH" "$STAGING_APP_PATH/Contents/Resources/"
chmod +x "$STAGING_APP_PATH/Contents/MacOS/$EXECUTABLE_NAME"

BUNDLED_RUNTIME_PATH="$STAGING_APP_PATH/Contents/Resources/$RESOURCE_BUNDLE_NAME/Contents/Resources/Resources/RuntimeSupport"
if [[ ! -d "$BUNDLED_RUNTIME_PATH" ]]; then
  echo "Bundled RuntimeSupport not found at: $BUNDLED_RUNTIME_PATH" >&2
  exit 1
fi

cat > "$STAGING_APP_PATH/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>AIUsageTrackerApp</string>
    <key>CFBundleIdentifier</key>
    <string>com.maksym.aiusagetracker</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>AIUsageTracker</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "==> Installing to $INSTALL_PATH"
rm -rf "$INSTALL_PATH"
cp -R "$STAGING_APP_PATH" /Applications/

echo "==> Removing quarantine flag if present"
xattr -dr com.apple.quarantine "$INSTALL_PATH" 2>/dev/null || true

echo "==> Ad-hoc signing app bundle"
codesign --force --deep --sign - "$INSTALL_PATH"

echo "==> Opening app"
open "$INSTALL_PATH"

echo "Done: $INSTALL_PATH"
