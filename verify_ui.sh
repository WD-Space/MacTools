#!/bin/bash
# verify_ui.sh — 严格遵守「杀旧进程 → 重打包到 /Applications → open → 截图自验」纪律。
# 场景切换走本地控制文件（不经过 LaunchServices，避免 SwiftUI 每次新建窗口）；
# 截图失败时用离屏渲染降级（零屏幕录制 TCC）。
# 截图仅写入 /tmp/mactools-shots/ 供本地读图自验，不拷入仓库（避免携带本机桌面信息）。
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"
APP="/Applications/MacTools.app"
BID="com.mactools.app"
EXE="$APP/Contents/MacOS/mactools"
SHOTS="/tmp/mactools-shots"
mkdir -p "$SHOTS"
rm -f "$SHOTS"/*.png

# 本门禁会重新打包 /Applications/MacTools.app，而 adhoc 签名的 cdhash 每次都变，
# 「辅助功能」授权却绑在上一个 cdhash 上。若不还原，跑一次门禁就会让用户已经
# 授权好的滚动工具重新失效。因此先备份用户当前安装的包，退出时整体还原。
APP_BACKUP="/tmp/mactools-app-pre-verify-$$"
if [[ -d "$APP" ]]; then
    cp -R "$APP" "$APP_BACKUP"
fi
restore_user_app() {
    pkill -f "$EXE" 2>/dev/null || true
    /bin/sleep 0.4
    if [[ -d "$APP_BACKUP" ]]; then
        [[ -d "$APP" ]] && mv "$APP" "/tmp/mactools-verify-app-$(date +%s)"
        mv "$APP_BACKUP" "$APP"
        /usr/bin/open "$APP" >/dev/null 2>&1 || true
        echo "  ✓ 已还原验证前的 App（签名与授权记录保持一致）"
    fi
}
trap restore_user_app EXIT

echo "━━ 1/6 杀旧进程 ━━"
osascript -e "tell application id \"$BID\" to quit" >/dev/null 2>&1 || true
pkill -f "$EXE" 2>/dev/null || true
for _ in $(seq 1 20); do pgrep -f "$EXE" >/dev/null || break; /bin/sleep 0.2; done
if pgrep -f "$EXE" >/dev/null; then echo "✗ 旧进程仍在"; exit 1; fi
# 不删用户的滚动策略：门禁只截图，不需要改写滚轮；删掉会让用户下次启动时
# 滚动工具变成停用状态（enabled=false），属于验证脚本对用户环境的副作用。
# 移走（不删除）旧窗口恢复状态，保证每次自验从单个干净窗口开始。
SS_DIR="$HOME/Library/Saved Application State/$BID.savedState"
if [[ -d "$SS_DIR" ]]; then
    mv "$SS_DIR" "/tmp/mactools-savedstate-$(date +%s)" 2>/dev/null || true
fi
echo "  ✓ 无残留进程，窗口恢复状态已重置（滚动策略保留）"

echo "━━ 2/6 重新打包部署到 /Applications ━━"
./build_app.sh "$APP" | tail -14

echo "━━ 3/6 签名 + 自检复核 ━━"
codesign --verify --deep --strict "$APP"
codesign -dv "$APP" 2>&1 | grep -E 'Identifier|TeamIdentifier|Runtime' || true
"$EXE" --self-test | tail -5
echo "  ✓ 工具全部内置，无需自注册"

echo "━━ 4/6 open ━━"
open "$APP"
for _ in $(seq 1 40); do pgrep -f "$EXE" >/dev/null && break; /bin/sleep 0.3; done
pgrep -f "$EXE" >/dev/null || { echo "✗ App 未启动"; exit 1; }
/bin/sleep 1.5
echo "  ✓ 进程已启动"

echo "━━ 5/6 分场景截图 ━━"
CONTROL="/tmp/mactools-scene.json"
rm -f "$CONTROL"
emit() {
    printf '{"scene":"%s","path":"%s","nonce":"%s-%s"}\n' \
        "$1" "$2" "$(date +%s)" "$RANDOM" > "$CONTROL"
}
capture() {
    local scene="$1" name="$2" out="$SHOTS/$2.png"
    # Stage Manager 或别的 App 在前台时，screencapture 会抓到错误窗口；
    # 每张图前先把 MacTools 激活到前台，再切场景。
    /usr/bin/open -a "$APP" >/dev/null 2>&1
    /bin/sleep 0.4
    emit "$scene" ""
    /bin/sleep 1.0
    # 无「屏幕录制」授权时 screencapture 可能只产出一张很小的纯色图，用体积做启发式判定。
    if screencapture -x -o "$out" 2>/dev/null && [[ -s "$out" ]] \
       && [[ "$(stat -f%z "$out")" -gt 20000 ]]; then
        echo "  ✓ $name.png（$(stat -f%z "$out") bytes · screencapture）"
        return
    fi
    rm -f "$out"
    emit "$scene" "$out"
    for _ in $(seq 1 20); do [[ -s "$out" ]] && break; /bin/sleep 0.3; done
    if [[ -s "$out" ]]; then
        echo "  ✓ $name.png（$(stat -f%z "$out") bytes · 离屏渲染降级）"
    else
        echo "  ⚠ $name.png 跳过：无屏幕录制授权且离屏渲染不可用（此项 UI 未验证）"
    fi
}
capture tools        main
capture archive      archive
capture scroll       scroll
capture newfile      newfile
capture permissions  permissions
capture settings     settings
capture about        about

echo "━━ 6/6 截图清单（供读图自验）━━"
ls -la "$SHOTS"
echo "读图自验在 /tmp/mactools-shots/ 完成；截图不入库。"
