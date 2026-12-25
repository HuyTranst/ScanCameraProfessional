#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_PATH="$ROOT_DIR/source/build/ios/iphoneos/Runner.app"
PAYLOAD_DIR="$ROOT_DIR/source/build/ios/Payload"
OUT_IPA="$ROOT_DIR/Build/ScanCameraProfessional.ipa"

if [ ! -d "$APP_PATH" ]; then
  echo "Runner.app not found at $APP_PATH. Run 'flutter build ios --release --no-codesign' first."
  exit 1
fi

rm -rf "$PAYLOAD_DIR"
mkdir -p "$PAYLOAD_DIR"
cp -R "$APP_PATH" "$PAYLOAD_DIR/Runner.app"

# Nếu có ldid trên macOS runner, gắn entitlements cho TrollStore (không cần Apple Developer trả phí)
if command -v ldid >/dev/null 2>&1 && [ -f "$ROOT_DIR/ios/Entitlements.plist" ]; then
  ldid -S"$ROOT_DIR/ios/Entitlements.plist" "$PAYLOAD_DIR/Runner.app/Runner" || true
fi

mkdir -p "$ROOT_DIR/Build"
(cd "$ROOT_DIR/source/build/ios" && zip -qry "$OUT_IPA" Payload)
echo "Created TrollStore IPA at: $OUT_IPA"
