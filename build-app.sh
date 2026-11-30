#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="MacCare"
BUILD_DIR="$ROOT_DIR/.build/release"
APP_BUNDLE="$ROOT_DIR/dist/${APP_NAME}.app"
ICONSET_DIR="$ROOT_DIR/.build/AppIcon.iconset"
ICNS_PATH="$APP_BUNDLE/Contents/Resources/AppIcon.icns"

echo "==> Building ${APP_NAME} (release)..."
cd "$ROOT_DIR"
swift build -c release

echo "==> Generating Retina AppIcon.icns..."
swift "$ROOT_DIR/scripts/generate-icon.swift" "$ICONSET_DIR"

echo "==> Packaging ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BUILD_DIR/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
/usr/bin/iconutil -c icns "$ICONSET_DIR" -o "$ICNS_PATH"

cat > "$APP_BUNDLE/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>MacCare</string>
    <key>CFBundleExecutable</key>
    <string>MacCare</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>local.maccare.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>MacCare</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.1.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSDesktopFolderUsageDescription</key>
    <string>Allow MacCare to scan Desktop files in Space Lens and look for junk or threats.</string>
    <key>NSDocumentsFolderUsageDescription</key>
    <string>Allow MacCare to inspect Documents in Space Lens and look for junk or threats.</string>
    <key>NSDownloadsFolderUsageDescription</key>
    <string>Allow MacCare to scan Downloads for old DMG installers, junk, and threats.</string>
    <key>NSAppDataUsageDescription</key>
    <string>MacCare needs permission to find app caches, logs, and leftovers.</string>
</dict>
</plist>
EOF

# Ad-hoc sign locally for macOS execution
codesign --force --deep --sign - "$APP_BUNDLE"

# Touch bundle so Finder/Dock refreshes the icon cache immediately
touch "$APP_BUNDLE"

echo "==> Done! Launch with:"
echo "    open \"$APP_BUNDLE\""
