#!/bin/bash
# verify_self.sh — 纯逻辑门禁，无需 GUI / TCC 授权。任何一项失败都不允许发布。
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

swift build -c release --disable-sandbox
BIN="$PROJECT_DIR/.build/release/mactools"

echo "── --self-test ──"
"$BIN" --self-test
echo "── --backends ──"
"$BIN" --backends
echo "── --version ──"
"$BIN" --version

echo "── 文档完整性 ──"
for F in README.md README.en.md docs/ARCHITECTURE.md THIRD_PARTY_LICENSES/NOTES.md; do
    [[ -s "$F" ]] || { echo "✗ 文档缺失或为空：$F"; exit 1; }
done
grep -q 'README.en.md' README.md || { echo "✗ README.md 缺少英文互链"; exit 1; }
grep -q 'README.md' README.en.md || { echo "✗ README.en.md 缺少中文互链"; exit 1; }
# 仓库不保留截图（避免携带本机桌面环境信息），README 不应再引用图片。
if grep -qE '!\[[^]]*\]\([^)]*\.(png|jpg|jpeg)' README.md README.en.md; then
    echo "✗ README 仍引用本地图片"; exit 1
fi

echo "── entitlements 与 Finder 扩展配置 ──"
/usr/bin/plutil -lint MacTools.entitlements
/usr/bin/plutil -lint Resources/FinderSync-Info.plist
/usr/bin/plutil -lint Resources/FinderSync.entitlements
[[ -s FinderExtension/MacToolsFinderSync.swift ]] || { echo "✗ Finder 扩展源码缺失"; exit 1; }
grep -q 'com.apple.FinderSync' Resources/FinderSync-Info.plist || { echo "✗ 扩展点声明缺失"; exit 1; }

echo "── 构建脚本语法 ──"
bash -n build_app.sh
bash -n build_release.sh

echo "── 新建文件冒烟 ──"
TMP_DIR="$(mktemp -d /tmp/mactools-XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT
"$BIN" --new-file --template txt --name qa --dir "$TMP_DIR" > /dev/null
[[ -f "$TMP_DIR/qa.txt" ]] || { echo "✗ 未生成 qa.txt"; exit 1; }
"$BIN" --new-file --template txt --name qa --dir "$TMP_DIR" > /dev/null
[[ -f "$TMP_DIR/qa 2.txt" ]] || { echo "✗ 重名未自动递增"; exit 1; }
if "$BIN" --new-file --template txt --name '../evil' --dir "$TMP_DIR" >/dev/null 2>&1; then
    echo "✗ 文件名穿越未被拒绝"; exit 1
fi
if "$BIN" --new-file --template txt --dir /Applications >/dev/null 2>&1; then
    echo "✗ 系统目录未被拒绝"; exit 1
fi
echo "  ✓ 正常创建 / 重名递增 / 负例被拒"

echo "✓ verify_self 全绿"
