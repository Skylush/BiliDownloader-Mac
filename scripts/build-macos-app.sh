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

codesign --force --deep --sign - "$APP_BUNDLE"
echo "Built $APP_BUNDLE"
