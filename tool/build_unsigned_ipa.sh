#!/usr/bin/env bash
# 用 swiftc 交叉编译出 iOS 未签名 ipa
# 1) 把 Gateway.swift / Nas.swift 追加进主源文件；2) 注入默认账号密码；
# 3) 在「家里」头部下方插入 G100P 状态条 + 飞牛 NAS 状态条；4) 刷新间隔统一改成 2 秒。
# 重跑标签：re-run 2s refresh (v1.8)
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
for extra in Gateway.swift Nas.swift; do
  if [ -f "$ROOT/ios/$extra" ]; then
    printf '\n' >> "$SRC"
    cat "$ROOT/ios/$extra" >> "$SRC"
    echo "appended: ios/$extra"
  else
    echo "WARN: ios/$extra missing"
  fi
done

python3 - "$SRC" "$PORTAL_USER" "$PORTAL_PASS" <<'PY'
import sys, io
path, user, pwd = sys.argv[1], sys.argv[2], sys.argv[3]
s = io.open(path, encoding='utf-8').read()
reps = [
    ('@Published var username: String = ""', '@Published var username: String = "%s"' % user),
    ('@Published var password: String = ""', '@Published var password: String = "%s"' % pwd),
    ('username = d.string(forKey: userKey) ?? ""', 'username = d.string(forKey: userKey) ?? "%s"' % user),
    ('\n                ForEach(Catalog.groups) { group in\n',
     '\n                GatewayBar()\n                NasBar()\n                ForEach(Catalog.groups) { group in\n'),
]
reps_all = [
    # 刷新间隔统一 2 秒（G100P 卡、NAS 卡各一处）
    ('try? await Task.sleep(nanoseconds: 5 * 1_000_000_000)',
     'try? await Task.sleep(nanoseconds: 2 * 1_000_000_000)'),
    ('HomePanel/1.5 (iPhone)', 'HomePanel/1.8 (iPhone)'),
    ('HomePanel/1.6 (iPhone)', 'HomePanel/1.8 (iPhone)'),
]
for old, new in reps:
    if old in s:
        s = s.replace(old, new, 1)
        print('patched:', old.strip()[:48])
    else:
        print('MISS:', old.strip()[:48])
for old, new in reps_all:
    n = s.count(old)
    if n:
        s = s.replace(old, new)
        print('patched x%d:' % n, old.strip()[:48])
    else:
        print('MISS:', old.strip()[:48])
io.open(path, 'w', encoding='utf-8').write(s)
assert '"%s"' % pwd in s, 'password not patched'
assert 'GatewayBar()' in s, 'GatewayBar not inserted'
assert 'NasBar()' in s, 'NasBar not inserted'
assert 'nanoseconds: 2 * 1_000_000_000' in s, 'refresh interval not patched'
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
