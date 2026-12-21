[🇨🇳 中文](README.md) · [🇺🇸 English](README.en.md)

MacTools 是一个轻量的 macOS 工具箱：**常用工具直接内置，不下载任何二进制**。打开就能用。

## 它能做什么

- **鼠标滚动**：把滚轮方向改成 Windows 习惯，按屏幕刷新率逐帧平滑输出。一个默认速度 + 按 App 单独调速率，设置简单直白。
- **访达右键新建文件**：文件夹空白处右键 → 新建文件 → TXT / Markdown / JSON / Python / Shell，重名自动加序号。另有 ⌃⌥⌘N 全局快捷键和 Dock 右键菜单。
- **解压**：zip / tar / gz 用 macOS 自带命令；rar / 7z 复用你本机已安装的 `unar` / `7zz`，不打包、不下载。（仅解压，不含压缩）
- **配套应用**：在一个页面里检测并打开同作者的 SkillReader、AI Mac Cleaner；没装就一键跳到 GitHub Releases 下载。

## 安装

**方式一：DMG**

打开 DMG，把 `MacTools.app` 拖进「应用程序」。首次打开若被 Gatekeeper 拦截，右键点 App 选「打开」。

**方式二：源码构建**

需要 macOS 14 及以上、Xcode Command Line Tools。在项目根目录执行：

```bash
./build_app.sh
open /Applications/MacTools.app
```

`build_app.sh` 会编译 release、生成图标与 Info.plist、编译 Finder Sync 扩展、分层 adhoc 签名，然后整体替换部署到 `/Applications/MacTools.app`。发布门禁：

```bash
./verify_self.sh
```

## 使用

1. 左侧「工具」里直接点开三个工具，不需要启用或安装。
2. **鼠标滚动**需要一次「辅助功能」授权：到「鼠标滚动」页点「一键修复授权」，在系统设置里允许一次，回到 App 会自动重试。滚动工具页顶部单独显示**事件监听状态**，开关开着但监听没起来说明授权失效。
3. **新建文件**：最自然的是访达空白处右键（首次到「新建文件 → 打开扩展设置」勾选 **MacToolsFinder**，必要时重启访达）；最快的是 **⌃⌥⌘N** 全局快捷键；右键 Dock 图标也能一步在桌面新建各类文件。扩展只提供菜单，文件由主程序写入，不需要自动化授权；主程序没开着会被自动拉起。
4. **解压**把压缩包拖进窗口即可，解压到压缩包所在目录。
5. 菜单栏扳手图标可以打开任意工具或新建文件。设置页可开关开机自启、隐藏菜单栏图标、隐藏程序坞图标；两者至少保留一个可见入口。
6. **配套应用**里能看到 SkillReader / AI Mac Cleaner 是否已安装：已装点「打开」直接启动，没装点「去安装」跳转 GitHub 下载。MacTools 不捆绑、不下载它们。

> adhoc 签名每次重打包都会换 cdhash，而系统「辅助功能」里旧授权绑在上一个哈希上。重打包后请到「鼠标滚动」页走一次「一键修复授权」：它会清掉旧记录并打开系统设置，把 MacTools 开关重新打开即可，回到 App 会自动重建事件监听。

## 架构

- 单一 SwiftPM executable target，零 SwiftPM 第三方依赖。
- 三个工具的实现直接编译进宿主：`Tools/` 里是纯逻辑，`UI/` 是 SwiftUI 界面，`MacToolsApp.swift` 负责菜单栏 / Dock 菜单 / 全局快捷键 / URL 路由 / CLI。
- `Providers/ScrollEngine.swift` + `ScrollSmoother.swift` 负责滚轮事件接管：CGEventTap 专用线程 + CVDisplayLink 帧时钟 + 指数衰减累加器 + 连续像素事件直投前台进程。
- `FinderExtension/` 是单独编译的 Finder Sync 扩展，只负责提供右键菜单，不写文件；通过 `mactool://newfile` 把目录和模板交给主程序。
- `SystemBinaries.swift` 是绝对路径白名单，`ProcessRunner.swift` 用参数数组、不走 shell，也不继承 `DYLD_*`。

详见 `docs/ARCHITECTURE.md`。

## 许可证

MIT。第三方许可证见 `THIRD_PARTY_LICENSES/`。
