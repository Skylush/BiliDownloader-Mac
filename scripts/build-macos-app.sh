#!/bin/zsh
set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
BUILD_CONFIG="${1:-release}"
APP_BUNDLE="$PROJECT_DIR/dist/BiliDownloader.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"

cd "$PROJECT_DIR"
swift build --disable-sandbox -c "$BUILD_CONFIG"
BIN_DIR="$(swift build --disable-sandbox -c "$BUILD_CONFIG" --show-bin-path)"

rm -rf "$APP_BUNDLE"
mkdir -p "$CONTENTS_DIR/MacOS" "$CONTENTS_DIR/Resources"
install -m 755 "$BIN_DIR/BiliDownloader" "$CONTENTS_DIR/MacOS/BiliDownloader"
install -m 644 "$PROJECT_DIR/macOS/BiliDownloader/Info.plist" "$CONTENTS_DIR/Info.plist"

if [[ -n "${APP_VERSION:-}" ]]; then
    if [[ ! "$APP_VERSION" =~ '^[0-9]+([.][0-9]+){1,2}$' ]]; then
        echo "APP_VERSION must look like 1.0 or 1.0.0" >&2
        exit 1
    fi
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $APP_VERSION" "$CONTENTS_DIR/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${GITHUB_RUN_NUMBER:-1}" "$CONTENTS_DIR/Info.plist"
fi

codesign --force --deep --sign - "$APP_BUNDLE"
echo "Built $APP_BUNDLE"
