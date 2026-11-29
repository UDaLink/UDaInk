#!/bin/bash
# 构建可运行的 UDaInkPrompt.app（SwiftPM + ad-hoc 签名）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${1:-debug}"
RUN_AFTER="${2:-}"

cd "$ROOT"
swift build -c "$CONFIG" --product UDaInkPrompt
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

APP_NAME="UDaInkPrompt"
APP_DIR="$ROOT/build/$APP_NAME.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BIN_DIR/$APP_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
printf 'APPL????' > "$APP_DIR/Contents/PkgInfo"
if [ -f "$ROOT/Resources/$APP_NAME.icns" ]; then
    cp "$ROOT/Resources/$APP_NAME.icns" "$APP_DIR/Contents/Resources/$APP_NAME.icns"
fi

codesign --force --sign - "$APP_DIR" >/dev/null 2>&1 || true
touch "$APP_DIR"

echo "✅ $APP_DIR"

if [ "$RUN_AFTER" = "--run" ]; then
    open "$APP_DIR"
fi
