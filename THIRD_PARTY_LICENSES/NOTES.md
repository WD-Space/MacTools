# 第三方组件与许可边界

MacTools 本体为 MIT，不捆绑、不链接、不分发任何第三方命令行二进制。

## 本机可选命令：unar / lsar（XADMaster）与 7zz

- XADMaster 为 LGPL-2.1-or-later，提供 `unar` / `lsar`；7-Zip 主要为 LGPL-2.1-or-later，提供 `7zz`。
- MacTools 只探测用户机器上已安装的这些命令（Homebrew 常见路径），经独立子进程用参数数组调用，不捆绑、不分发、不自动下载。用户可随时自行删除。许可文本见 `XADMaster.txt`、`7-Zip.txt`。

## macOS 自带命令

`unzip` / `tar` / `ditto` / `shasum` 等由系统提供，经 `SystemBinaries` 绝对路径白名单调用，不随 App 附带。相关开源组件（libarchive、Info-ZIP 等）的许可归各自项目。

## 宿主自身

宿主只依赖 Apple 系统框架（SwiftUI / AppKit / CoreGraphics / CoreVideo / PDFKit / ApplicationServices / ServiceManagement），零 SwiftPM 第三方依赖。`MacTools.entitlements` 只声明 `com.apple.security.automation.apple-events`；Finder 扩展单独沙箱化，且不写文件。
