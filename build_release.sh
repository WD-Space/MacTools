#!/bin/bash
# build_release.sh — 以 --self-test 为门禁，产出 DMG + SHA-256。
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

TMP_APP="$(mktemp -d)/MacTools.app"
echo "━━ 1/4 打包到临时目录 ━━"
./build_app.sh "$TMP_APP" > /tmp/mactools-build.log 2>&1 || { cat /tmp/mactools-build.log; exit 1; }

echo "━━ 2/4 门禁 ━━"
EXE="$TMP_APP/Contents/MacOS/mactools"
"$EXE" --self-test
codesign --verify --deep --strict "$TMP_APP"
echo "  ✓ 自检与签名校验通过"

echo "━━ 3/4 组装 DMG 内容 ━━"
DMG_SRC="$(mktemp -d)"
cp -R "$TMP_APP" "$DMG_SRC/"
cp "$PROJECT_DIR/README.md" "$PROJECT_DIR/README.en.md" "$DMG_SRC/"
# docs/ 是给开发者看的架构文档，不进 DMG；许可证必须随包附带。
cp -R "$PROJECT_DIR/THIRD_PARTY_LICENSES" "$DMG_SRC/"
ln -s /Applications "$DMG_SRC/Applications"

mkdir -p "$PROJECT_DIR/dist"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$TMP_APP/Contents/Info.plist")"
DMG_NAME="MacTools-$VERSION.dmg"
DMG_PATH="$PROJECT_DIR/dist/$DMG_NAME"
hdiutil create -volname "MacTools $VERSION" -srcfolder "$DMG_SRC" -ov -format UDZO "$DMG_PATH" > /dev/null

echo "━━ 4/4 校验 ━━"
(cd "$PROJECT_DIR/dist" && shasum -a 256 "$DMG_NAME" > "$DMG_NAME.sha256")
(cd "$PROJECT_DIR/dist" && shasum -a 256 -c "$DMG_NAME.sha256")
hdiutil verify "$DMG_PATH" > /dev/null
echo "✓ $DMG_PATH"
echo "✓ $DMG_PATH.sha256"
