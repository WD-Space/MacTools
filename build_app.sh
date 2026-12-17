#!/bin/bash
# build_app.sh — 编译 release、生成版本文件、组装 .app bundle、adhoc 签名。
# 用法：./build_app.sh [目标路径]   默认 /Applications/MacTools.app
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
RAW_TARGET="${1:-/Applications/MacTools.app}"
APP_NAME="MacTools"
CLI_NAME="mactools"
BUNDLE_ID="com.mactools.app"

# codesign 会在被签 bundle 的 MacOS/ 下创建并删除 *.cstemp；系统安全策略会
# 拦截 /Applications 下的这类删除，导致 CodeResources 记了一个已不存在的文件
# （"a sealed resource is missing or invalid"）。因此部署到 /Applications 时
# 一律先在临时目录完整构建+签名，最后用 rename 整体替换，不产生受保护目录内
# 的删除。build_release.sh 传临时路径，走原路径。
DEPLOY_TARGET=""
if [[ "$RAW_TARGET" == /Applications/* ]]; then
    DEPLOY_TARGET="$RAW_TARGET"
    TARGET="$(mktemp -d)/MacTools.app"
else
    TARGET="$RAW_TARGET"
fi

# ── 日期制版本号 YYYY.M.D-N（UI 显示用）+ 整数 build（版本比较用）──
Y=$(date +%Y); M=$(date +%m); D=$(date +%d)
YM=$(date +%Y%m%d)
M_DISPLAY=${M#0}; D_DISPLAY=${D#0}
TODAY="$Y.$M_DISPLAY.$D_DISPLAY"
STATE_FILE="$PROJECT_DIR/.build_version_state"
if [[ -f "$STATE_FILE" ]]; then
    OLD=$(cat "$STATE_FILE" 2>/dev/null || echo "")
    OLD_DATE="${OLD%%:*}"; OLD_COUNT="${OLD##*:}"
    case "$OLD_COUNT" in (*[!0-9]*|"") OLD_COUNT=0;; esac
else
    OLD_DATE=""; OLD_COUNT=0
fi
if [[ "$OLD_DATE" == "$TODAY" ]]; then COUNT=$((OLD_COUNT + 1)); else COUNT=1; fi
if [[ "$COUNT" -eq 1 ]]; then APP_VERSION="$TODAY"; else APP_VERSION="$TODAY-$COUNT"; fi
APP_VERSION_SHORT="$TODAY"
# 12 位整数：YYYYMMDD + 当日构建序号，可直接用 <= 比较，避开日期版本不可比较的坑。
HOST_BUILD="${YM}$(printf '%02d' "$COUNT")"

cd "$PROJECT_DIR"
echo "$TODAY:$COUNT" > "$STATE_FILE"

# 两份 generated.swift 以基线值入库，保证干净 clone 直接可编译。
# 打包时临时覆盖为真实版本；trap 在退出前还原，构建后 git 工作区保持干净。
GEN_VERSION="$PROJECT_DIR/Sources/MacTools/AppVersion.generated.swift"
GEN_BUILD="$PROJECT_DIR/Sources/MacTools/HostBuild.generated.swift"
GEN_BACKUP="$(mktemp -d)"
cp "$GEN_VERSION" "$GEN_BACKUP/AppVersion.generated.swift"
cp "$GEN_BUILD" "$GEN_BACKUP/HostBuild.generated.swift"
restore_generated() {
    cp "$GEN_BACKUP/AppVersion.generated.swift" "$GEN_VERSION"
    cp "$GEN_BACKUP/HostBuild.generated.swift" "$GEN_BUILD"
    rm -rf "$GEN_BACKUP"
}
trap restore_generated EXIT
cat > "$GEN_VERSION" <<SWIFT
// 自动生成 —— 由 build_app.sh 写入，打包后由 trap 还原为入库基线。
import Foundation
enum AppVersion {
    nonisolated static let display = "$APP_VERSION"
    nonisolated static let short = "$APP_VERSION_SHORT"
}
SWIFT

cat > "$GEN_BUILD" <<SWIFT
// 自动生成 —— 由 build_app.sh 写入，打包后由 trap 还原为入库基线。
// 整数 build，便于比较与展示。
import Foundation
enum HostBuild {
    nonisolated static let current: Int = $HOST_BUILD
}
SWIFT
echo "  版本：$APP_VERSION  HostBuild：$HOST_BUILD"

echo "━━ 1/8 编译 release ━━"
swift build -c release --disable-sandbox
BIN="$PROJECT_DIR/.build/release/$CLI_NAME"
[[ -f "$BIN" ]] || { echo "✗ 编译产物未找到: $BIN"; exit 1; }

echo "━━ 2/8 图标 ━━"
ICON_PNG="$PROJECT_DIR/Sources/IconGen/MacTools.png"
if [[ ! -f "$ICON_PNG" ]]; then
    swift "$PROJECT_DIR/Sources/IconGen/render.swift" "$ICON_PNG"
fi
ICON_DIR="$(mktemp -d)"
mkdir -p "$ICON_DIR/icon.iconset"
for size in 16 32 64 128 256 512 1024; do
    sips -z "$size" "$size" "$ICON_PNG" --out "$ICON_DIR/icon.iconset/icon_${size}x${size}.png" > /dev/null
done
sips -z 32 32   "$ICON_PNG" --out "$ICON_DIR/icon.iconset/icon_16x16@2x.png"     > /dev/null
sips -z 64 64   "$ICON_PNG" --out "$ICON_DIR/icon.iconset/icon_32x32@2x.png"     > /dev/null
sips -z 256 256 "$ICON_PNG" --out "$ICON_DIR/icon.iconset/icon_128x128@2x.png"   > /dev/null
sips -z 512 512 "$ICON_PNG" --out "$ICON_DIR/icon.iconset/icon_256x256@2x.png"   > /dev/null
sips -z 1024 1024 "$ICON_PNG" --out "$ICON_DIR/icon.iconset/icon_512x512@2x.png" > /dev/null
iconutil -c icns "$ICON_DIR/icon.iconset" -o "$ICON_DIR/$APP_NAME.icns"

echo "━━ 3/8 组装 bundle（就地更新，不删除 /Applications 下已有文件）━━"
# 直接覆盖内容，不做 rm -rf：既不触碰可能仍在使用的可执行文件 inode，
# 也避免安全策略把「删除已部署 App」判为高危操作。
mkdir -p "$TARGET/Contents/MacOS" "$TARGET/Contents/Resources"
# 用截断写入而非 cp 覆盖：cp 在部分系统上会先 unlink 目标，这里明确只写不删。
cat "$BIN" > "$TARGET/Contents/MacOS/$CLI_NAME"
chmod +x "$TARGET/Contents/MacOS/$CLI_NAME"
cp "$ICON_DIR/$APP_NAME.icns" "$TARGET/Contents/Resources/$APP_NAME.icns"
rm -rf "$ICON_DIR"

# 第三方许可证随包附带。
cp -R "$PROJECT_DIR/THIRD_PARTY_LICENSES" "$TARGET/Contents/Resources/"

echo "━━ 4/8 Finder Sync 扩展（访达右键新建文件）━━"
# 手工编译 .appex：SwiftPM 的 executable 产物无法直接作为扩展包，
# 因此单独调用 swiftc，入口 _NSExtensionMain 由 FinderSync / PlugInKit 提供。
EXT="$TARGET/Contents/PlugIns/MacToolsFinder.appex"
mkdir -p "$EXT/Contents/MacOS"
cp "$PROJECT_DIR/Resources/FinderSync-Info.plist" "$EXT/Contents/Info.plist"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
HOST_TRIPLE="$(uname -m)-apple-macos14.0"
xcrun swiftc -swift-version 5 -O -sdk "$SDK" -target "$HOST_TRIPLE" \
    -module-name MacToolsFinder -parse-as-library -application-extension \
    -framework Cocoa -framework FinderSync \
    -Xlinker -e -Xlinker _NSExtensionMain \
    "$PROJECT_DIR"/FinderExtension/*.swift -o "$EXT/Contents/MacOS/MacToolsFinder"
# 先签嵌套扩展，再签外层 App；外层 codesign 会把嵌套签名纳入封印。
/usr/bin/codesign --force --sign - \
    --entitlements "$PROJECT_DIR/Resources/FinderSync.entitlements" "$EXT"
echo "  ✓ Finder Sync 扩展已编译并签名：$EXT"

echo "━━ 5/8 Info.plist ━━"
cat > "$TARGET/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
	<key>CFBundleDisplayName</key><string>MacTools</string>
	<key>CFBundleExecutable</key><string>mactools</string>
	<key>CFBundleIconFile</key><string>MacTools</string>
	<key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
	<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
	<key>CFBundleName</key><string>MacTools</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>$APP_VERSION_SHORT</string>
	<key>CFBundleVersion</key><string>$APP_VERSION</string>
	<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
	<key>LSMinimumSystemVersion</key><string>14.0</string>
	<key>NSHighResolutionCapable</key><true/>
	<key>NSQuitAlwaysKeepsWindows</key><false/>
	<key>NSPrincipalClass</key><string>NSApplication</string>
	<key>NSHumanReadableCopyright</key><string>© 2026 MacTools. MIT.</string>
	<key>NSAppleEventsUsageDescription</key><string>MacTools 需要读取访达当前窗口的路径，才能在那个位置新建文件。不会读取其他内容。</string>
	<key>NSAppleScriptUsageDescription</key><string>MacTools 需要读取访达当前窗口的路径，才能在那个位置新建文件。不会读取其他内容。</string>
	<key>NSAccessibilityUsageDescription</key><string>MacTools 需要「辅助功能」授权才能调整鼠标滚轮方向。不会记录任何按键内容。</string>
	<key>CFBundleURLTypes</key>
	<array><dict>
		<key>CFBundleURLName</key><string>com.mactools.newfile</string>
		<key>CFBundleURLSchemes</key><array><string>mactool</string></array>
	</dict></array>
</dict>
</plist>
PLIST

echo "━━ 6/8 adhoc 签名（hardened runtime + entitlements）━━"
# --options runtime 会默认禁掉 Apple Events，必须显式带 entitlements；
# 嵌套的 .appex 已在第 4 步单独签好，这里不传 --deep，避免覆盖它的签名与 entitlements。
# 不加 disable-library-validation（从不加载第三方 dylib）。
# 注意：adhoc 签名的 designated requirement 绑 cdhash，每次重编译都换哈希，TCC「辅助功能」
# 授权记录仍绑旧哈希 → 系统设置里开关显示已开，实际却拦不到事件。
# 试过显式指定 identifier-only requirement（不含 cdhash），实测 TCC 仍无法正确匹配
# （开关是开的但 AXIsProcessTrusted() 为 false），已回退。
# 结论：adhoc 签名下每次重打包都必须走一次「一键修复授权」重新勾选，这是系统限制；
# 只有换成 Developer ID 签名才能稳定授权，identifier-only requirement 无效。
codesign --force --sign - \
         --identifier "$BUNDLE_ID" \
         --options runtime \
         --entitlements "$PROJECT_DIR/MacTools.entitlements" \
         "$TARGET" 2>&1 | sed 's/^/  /'
# 先收进变量再匹配：grep -q 提前关闭管道会让 codesign 收到 SIGPIPE，
# 在 set -o pipefail 下会被误判为签名失败。
SIGN_INFO="$(codesign -dv "$TARGET" 2>&1 || true)"
if [[ "$SIGN_INFO" == *"Identifier=$BUNDLE_ID"* ]]; then
    echo "  ✓ 已签名（identifier=${BUNDLE_ID}）"
else
    echo "  ✗ 签名标识符不符预期"; echo "$SIGN_INFO"; exit 1
fi
codesign --verify --deep --strict "$TARGET" || { echo "  ✗ 签名校验失败"; exit 1; }
echo "  ✓ codesign --verify --deep --strict 通过"

echo "━━ 7/8 验证 ━━"
# 不做任何删除操作（包括窗口状态目录）；窗口尺寸记忆不影响功能验证。
/usr/bin/plutil -lint "$TARGET/Contents/Info.plist" > /dev/null
[[ -x "$TARGET/Contents/MacOS/$CLI_NAME" ]] && echo "  ✓ 可执行文件就绪"
[[ -x "$EXT/Contents/MacOS/MacToolsFinder" ]] || { echo "✗ Finder 扩展未就绪"; exit 1; }
echo "  ✓ Finder 扩展就绪"

echo "━━ 8/8 部署 ━━"
if [[ -n "$DEPLOY_TARGET" ]]; then
    # rename 而非 rm：不触发 /Applications 下的删除拦截；旧包留一份到 /tmp 便于回滚。
    if [[ -d "$DEPLOY_TARGET" ]]; then
        mv "$DEPLOY_TARGET" "/tmp/MacTools-old-$(date +%s)"
    fi
    mkdir -p "$(dirname "$DEPLOY_TARGET")"
    mv "$TARGET" "$DEPLOY_TARGET"
    TARGET="$DEPLOY_TARGET"
    codesign --verify --deep --strict "$TARGET" || { echo "  ✗ 部署后签名校验失败"; exit 1; }
    echo "  ✓ 整体替换完成，签名校验通过"
else
    echo "  ✓ 临时包，未部署"
fi

echo ""
echo "✓ 已生成：$TARGET"
echo "  启动：open \"$TARGET\""
