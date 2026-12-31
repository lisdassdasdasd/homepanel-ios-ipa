#!/usr/bin/env bash
# 用 swiftc 交叉编译出 iOS 未签名 ipa
# 编译前把默认账号密码写进去，做到“打开即用”。
set -euo pipefail

ROOT="${SRC_DIR:-$(cd "$(dirname "$0")/.." && pwd)}"
OUT="$ROOT/build"
APP="$OUT/Payload/HomePanel.app"
LOG="$OUT/build.log"
PORTAL_USER="${PORTAL_USER:-home}"
PORTAL_PASS="${PORTAL_PASS:-Kl-home-2026x}"

rm -rf "$OUT"
mkdir -p "$APP"
exec > >(tee "$LOG") 2>&1

SRC="$OUT/App.swift"
cp "$ROOT/ios/App.swift" "$SRC"

python3 - "$SRC" "$PORTAL_USER" "$PORTAL_PASS" <<'PY'
import sys, io
path, user, pwd = sys.argv[1], sys.argv[2], sys.argv[3]
s = io.open(path, encoding='utf-8').read()
reps = [
    ('@Published var username: String = ""', '@Published var username: String = "%s"' % user),
    ('@Published var password: String = ""', '@Published var password: String = "%s"' % pwd),
    ('username = d.string(forKey: userKey) ?? ""', 'username = d.string(forKey: userKey) ?? "%s"' % user),
]
for old, new in reps:
    if old in s:
        s = s.replace(old, new)
        print('patched:', old[:40])
    else:
        print('MISS:', old[:40])
io.open(path, 'w', encoding='utf-8').write(s)
assert '"%s"' % pwd in s, 'password not patched'
PY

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
  "$SRC" \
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
