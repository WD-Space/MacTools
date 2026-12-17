import Foundation

/// `--new-file --choose` 的启动模式桥。
///
/// 不能走 CLIRunner：MacToolsApp.swift 里 `CLIRunner.run` 用 DispatchSemaphore
/// 阻塞主线程，任何 MainActor 任务（含 AppKit 模态面板）都会卡死到 180s 超时。
/// 因此该命令不调用 `exit()`，让 App 正常启动成一个 .accessory、无主窗口的进程，
/// 由 AppDelegate 在 finishLaunching 后弹出面板。
enum QuickActionLaunch {
    /// 只在 App 启动阶段由主线程写一次，之后只读。
    static var isPanelMode = false
    static var pendingArgs: [String] = []

    static func shouldEnterPanelMode(_ args: [String]) -> Bool {
        args.first == "--new-file" && args.contains("--choose")
    }

    static func enter(_ args: [String]) {
        isPanelMode = true
        pendingArgs = args
    }
}
