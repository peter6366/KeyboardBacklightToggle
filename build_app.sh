#!/bin/bash
# Builds KeyboardBacklightToggle.app — a proper macOS app bundle with icon.
# Run this from inside the KeyboardBacklightToggle folder on your Mac.
set -e

APP_NAME="KeyboardBacklightToggle"
BUILD_DIR=".build/release"
APP_BUNDLE="${APP_NAME}.app"

echo "==> Kompiluji binárku..."
swift build -c release

echo "==> Vytvářím strukturu .app bundle..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

cp "${BUILD_DIR}/${APP_NAME}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
cp "Info.plist" "${APP_BUNDLE}/Contents/Info.plist"

echo "==> Generuji AppIcon.icns z AppIcon.iconset..."
if [ -d "AppIcon.iconset" ]; then
    iconutil -c icns "AppIcon.iconset" -o "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
else
    echo "VAROVÁNÍ: AppIcon.iconset nenalezen, appka bude bez ikonky."
fi

echo "==> Hotovo: ${APP_BUNDLE}"
echo "Můžeš appku přesunout např. do /Applications:"
echo "  mv \"${APP_BUNDLE}\" /Applications/"
