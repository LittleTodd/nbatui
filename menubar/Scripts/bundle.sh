#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

swift build -c release --arch arm64
BIN_DIR="$(swift build -c release --arch arm64 --show-bin-path)"
BIN_PATH="$BIN_DIR/NbaTuiMenuBar"

if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: compiled binary not found at $BIN_PATH" >&2
    exit 1
fi

OUTPUT_ROOT="${OUTPUT_DIR:-$ROOT_DIR/dist}"
APP_BUNDLE="$OUTPUT_ROOT/NBA Bar.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/NbaTuiMenuBar"
chmod +x "$MACOS_DIR/NbaTuiMenuBar"
cp "$ROOT_DIR/AppBundle/Info.plist" "$CONTENTS_DIR/Info.plist"

RAW_VERSION="${GITHUB_REF_NAME:-$(git describe --tags --abbrev=0 2>/dev/null || echo '1.0.0')}"
APP_VERSION="${RAW_VERSION#v}"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $APP_VERSION" "$CONTENTS_DIR/Info.plist"
BUILD_NUM="$(git rev-list --count HEAD 2>/dev/null || echo '1')"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUM" "$CONTENTS_DIR/Info.plist"
if [[ -f "$ROOT_DIR/AppBundle/AppIcon.icns" ]]; then
    cp "$ROOT_DIR/AppBundle/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi
printf 'APPL????' > "$CONTENTS_DIR/PkgInfo"

RESOURCE_BUNDLE="$BIN_DIR/NbaTuiMenuBar_NbaTuiMenuBar.bundle"
if [[ -d "$RESOURCE_BUNDLE" ]]; then
    cp -R "$RESOURCE_BUNDLE" "$RESOURCES_DIR/"
fi

LOGOS_DIR="$ROOT_DIR/Sources/NbaTuiMenuBar/Resources/Logos"
if [[ -d "$LOGOS_DIR" ]]; then
    cp -R "$LOGOS_DIR" "$RESOURCES_DIR/Logos"
fi

FONTS_DIR="$ROOT_DIR/Sources/NbaTuiMenuBar/Resources/Fonts"
if [[ -d "$FONTS_DIR" ]]; then
    cp -R "$FONTS_DIR" "$RESOURCES_DIR/Fonts"
fi

IMAGES_DIR="$ROOT_DIR/Sources/NbaTuiMenuBar/Resources/Images"
if [[ -d "$IMAGES_DIR" ]]; then
    cp -R "$IMAGES_DIR" "$RESOURCES_DIR/Images"
fi

SIGN_ID="${SIGN_IDENTITY:--}"
codesign --force --sign "$SIGN_ID" "$APP_BUNDLE"

echo "Built $APP_BUNDLE (signed with '$SIGN_ID')"
