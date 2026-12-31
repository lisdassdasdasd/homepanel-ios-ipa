#!/usr/bin/env bash
# 用 swiftc 交叉编译出 iOS 未签名 ipa
set -euo pipefail

ROOT="${SRC_DIR:-$(cd "$(dirname "$0")/.." && pwd)}"
OUT="$ROOT/build"
APP="$OUT/Payload/HomePanel.app"
LOG="$OUT/build.log"

rm -rf "$OUT"
mkdir -p "$APP"
exec > >(tee "$LOG") 2>&1

echo "== 环境"
xcodebuild -version || true
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
echo "SDK=$SDK"
set -x
xcrun -sdk iphoneos swiftc \
  -sdk "$SDK" \
  -target arm64-apple-ios16.0 \
  -O \
  -parse-as-library \
  -emit-executable \
  -o "$APP/HomePanel" \
  "$ROOT/ios/App.swift" \
  -framework SwiftUI \
  -framework UIKit \
  -framework WebKit \
  -framework Security
set +x

echo "== 组装 .app"
cp "$ROOT/ios/Info.plist" "$APP/Info.plist"
for f in "$ROOT/ios/AppIcon60x60@2x.png" "$ROOT/ios/AppIcon60x60@3x.png"; do
  if [ -f "$f" ]; then cp "$f" "$APP/"; fi
done
chmod +x "$APP/HomePanel"
plutil -lint "$APP/Info.plist"

echo "== 打包 ipa"
(cd "$OUT" && zip -qry "HomePanel-unsigned.ipa" Payload)

BIN="$OUT/HomePanel-unsigned.ipa"
ls -lh "$BIN"
shasum -a 256 "$BIN" | tee "$OUT/sha256.txt"
