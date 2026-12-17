# MacTools 架构说明

## 1. 设计目标

**所有工具直接内置。** 不下载任何第三方二进制，侧栏里点开一个工具就是一段编译在宿主里的 Swift 代码。

代价是新增工具需要改宿主代码；换来的是极小的包体、零动态加载、零签名治理复杂度，以及"打开就能用"的确定性。

### 导航模型

没有"全部工具"中间页：三个工具直接平铺在 `NavigationSplitView` 侧栏，与"设置 / 关于"同级，任何时候侧栏都有选中项，工具之间一步互切。`AppState.selection` 默认 `SidebarItem.initial`（鼠标滚动），冷启动、菜单栏"打开 MacTools"、`mactool://` 场景路由都落到它。`SidebarItem` 只含 `.tool / .settings / .about` 三种，菜单栏工具项、Dock、`ShotRenderer` 场景均按此路由。

## 2. 目录

| 目录 | 职责 |
| --- | --- |
| `Model/Model.swift` | L10n、ToolError、ToolResult、FileTemplate、ScrollPolicy、ProcessSpec/Output |
| `Tools/` | 三个工具的纯逻辑：ScrollTool / ArchiveTool / NewFileTool，以及 ToolID 元数据 |
| `Providers/` | 滚动引擎：ScrollEngine（CGEventTap）+ ScrollSmoother（CVDisplayLink 帧时钟） |
| `Runtime/` | SystemBinaries（绝对路径白名单）、ProcessRunner（参数数组、非空 shell） |
| `Permissions/` | PermissionCenter：辅助功能 / 自动化授权、开机自启 |
| `UI/` | MainView / ToolViews / Components / AppState / SceneBridge / ShotRenderer |
| `Apps/` | CompanionApps：配套 App 清单与检测/打开/引导安装 |
| `QuickAction/` | 新建文件面板与 Finder 扩展 URL 处理 |
| `FinderExtension/` | 独立编译的 Finder Sync 扩展源码（不参与 SwiftPM 宿主 target） |
| `Resources/` | 扩展 Info.plist 与沙箱 entitlements |
| 顶层 | MacToolsApp.swift（@main / CLI / 菜单栏 / 全局快捷键 / URL 路由）、SelfTest.swift |

## 3. 三个工具

| 工具 | 实现 | 外部依赖 |
| --- | --- | --- |
| 鼠标滚动 | CGEventTap 改写 + CVDisplayLink 插值 | 辅助功能授权 |
| 新建文件 | FileManager + 模板内容 + 重名递增 | 无；访达右键由 Finder Sync 扩展提供 |
| 解压 | `/usr/bin/unzip`、`/usr/bin/tar` | rar/7z 复用本机 `unar`/`7zz`；仅解压，不含压缩 |

### 3.1 滚动事件链

`ScrollEngine` 在专用 `Thread` 的 CFRunLoop 上装 `.cgSessionEventTap`（非 root 下 `.cgHIDEventTap` 返回 NULL，故不用；用 `.defaultTap` 而非 `.listenOnly`，以便就地改写事件）。回调只做纯数值：按 `invertVertical` 翻转垂直轴（触控板本身已是连续平滑手势，按 `scrollWheelEventIsContinuous` 原样放行），按速率倍率缩放位移，改写 `deltaAxis / pointDeltaAxis / fixedPtDeltaAxis` 六个字段，以兼容读不同字段的各类 App。速率取值：前台 bundle id 命中 `appSpeedRates` 用该值，否则用 `defaultSpeed`，均钳制到 0.25~3——微信等自绘列表把像素位移当大跳跃，单独调低可恢复逐条流动感。刻意不提供修饰键 / 多段平滑参数等高级选项：普通用户不会用，settings 保持"默认值 + 按 App 微调"两档。回调始终返回**同一个** event 并 `passUnretained`，绝不触碰 AppKit / MainActor；收到 tapDisabled 事件时自动重新启用。

开启平滑时回调吞掉原事件，把带符号的行数位移交给 `ScrollSmoother`：

- `CVDisplayLink` 跟屏幕刷新出帧；拿不到时用 8ms 定时源兜底，两者都按真实 `dt` 推进。
- 带符号像素累加器每帧取 `alpha = 1 - exp(-dt / tau)`，取整像素送出并扣减；不足 1px 时补齐，总位移守恒。快速连滚往同一个累加器叠加，不会堆积成长尾队列；**反向滚动时立即丢弃旧惯性、以新位移重新起算**（`ScrollSmoother.accumulate`），避免"先抵消余量再转向"的粘滞感。
- 合成事件用 `.pixel` 单位、**保持鼠标滚轮语义**（`IsContinuous=0`，不带触控板 phase）——早先加 phase / `IsContinuous=1` 会被不少 App 当成不完整手势丢弃，表现为「开关开着却滚不动」。用 `eventSourceUserData` 写入私有标记 `MTSM`，事件经 `cgSessionEventTap` 投递；回到本 App 的 tap 时由该标记识别并原样放行，避免二次处理与递归。
- 两道保险：只处理逐行鼠标事件、`isActive()` 为假时原样传递。内部插值参数（基准像素 16、衰减时长 0.28s）固化在 `ScrollSmoother.Config`，不随策略变化。
- adhoc 重签会让 TCC 授权失效，所以每次重打包后都要走一次「一键修复授权」；回到 App 时 `applicationDidBecomeActive` 会重建 tap。

### 3.2 子进程安全

`SystemBinaries` 是绝对路径白名单，避免 PATH 被第三方 shim 污染。`ProcessRunner` 用 `Process.executableURL` + 参数数组，不经过 shell，只继承收窄后的环境变量，不继承 `DYLD_*`。两个管道在进程启动前就开后台线程读取，避免输出填满缓冲区导致假超时。

## 4. Finder 右键菜单

`FinderExtension/MacToolsFinderSync.swift` 是 `FIFinderSync` 子类。`build_app.sh` 用 `xcrun swiftc -parse-as-library -application-extension -Xlinker -e -Xlinker _NSExtensionMain` 单独编译，嵌入 `Contents/PlugIns/MacToolsFinder.appex`，先签扩展再签宿主。用户在「系统设置 → 通用 → 登录项与扩展 → 访达扩展」启用后，文件夹空白处右键与访达工具栏都会出现「新建文件」二级菜单。

扩展沙箱化且**不写文件**：它把 `targetedURL().path` 与模板 ID 编成 `mactool://newfile?dir=…&template=…`，由 `NSWorkspace.open` 交给未沙箱化的宿主。`SceneRouter` 识别该 host 后交给 `NewFileURLHandler`，目录过 `NewFileTool.validatedDirectory` 白名单，再调用 `NewFileTool.create`。宿主未运行时 LaunchServices 自动拉起。`choose=1` 则弹出独立 NSPanel 模板面板。

不依赖扩展的入口：⌃⌥⌘N 全局快捷键、Dock 右键菜单、菜单栏图标。

## 5. 配套应用

侧栏「系统」区的「配套应用」页（`CompanionAppsView`）检测并启动同作者的独立 App。清单在 `CompanionApps.all`（bundle id / 名称 / 图标 / GitHub Releases 地址），新增只需加一行：

- 检测：`NSWorkspace.urlForApplication(withBundleID:)`，按 bundle id 查本机是否安装，不读文件系统路径。
- 已安装：`NSWorkspace.openApplication(withBundleID:)` 直接启动，无需对方支持 URL scheme。
- 未安装：打开该 App 的 GitHub Releases 页引导下载。

当前清单：SkillReader（`com.hwd.skillreader`）、AI Mac Cleaner（`com.aicleaner.app`）。MacTools **不捆绑、不下载、不代管**这些 App，只是启动器；安装状态在 App 变为前台时刷新。

## 6. 状态与数据

全部落在 `UserDefaults`，无独立数据库：

- `MacTools.ScrollPolicy`：滚动策略（开关、翻转方向、默认速率、按 App 速率倍率、平滑开关）。
- `MacTools.EnabledTemplates`：新建文件右键菜单要显示的模板 ID 列表；主 App 写入，Finder 扩展通过共享偏好只读。
- `MacTools.HideStatusIcon`：菜单栏图标显隐。
- `MacTools.SmoothMigrationV2`：一次性迁移标记，把旧存档的平滑滚动切到新引擎默认值。
- `MacTools.QuickActionTemplate`：面板上次选用的模板 ID，下次打开时默认选中。

## 7. 构建与验证

- `build_app.sh`：日期制版本号 + 整数 build → release 编译 → 图标 → 组装 `.app` → 编译并签名 Finder 扩展 → Info.plist → 分层 adhoc 签名 → 验证 → 整体替换部署。
- `verify_self.sh`：编译 + 自检 + 系统后端列表 + 文档完整性 + plist lint + 构建脚本语法 + 新建文件正常/负例冒烟。
- `verify_ui.sh`：杀旧进程 → 重打包部署 → open → 控制文件切场景 → screencapture；无屏幕录制授权时用 `ImageRenderer` 离屏出图。
- `build_release.sh`：以 `--self-test` 为门禁，产出 DMG 与 SHA-256。

## 8. 法律边界

见 `THIRD_PARTY_LICENSES/NOTES.md`。宿主不链接、不分发任何第三方命令行工具。
