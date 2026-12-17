import Foundation
import AppKit
import ApplicationServices
import ServiceManagement

/// TCC 权限状态与引导。静默查询，不主动弹系统框 —— 由 App 内引导页统一提示，
/// 避免 adhoc 签名每次重编译都弹一次授权。
@MainActor
enum PermissionCenter {
    static var accessibilityGranted: Bool { AXIsProcessTrusted() }

    static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    static func openAutomationSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
    }

    /// 触发一次带提示的授权检查（用户主动点「去授权」时才调）。
    static func promptAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// 一键修复「开关显示已授权、实际却监听不到」的陈旧授权。
    ///
    /// adhoc 签名的 designated requirement 绑 cdhash；每次重新打包 App 都会换
    /// cdhash，而 TCC 里旧的「已允许」记录仍绑在上一个哈希上，于是系统设置里
    /// 开关是开的，`AXIsProcessTrusted()` 却返回 false、CGEventTap 创建失败。
    /// 单纯 toggle 开关不会重写 csreq，必须先清掉旧记录再走首次授权流程。
    /// 已实测 identifier-only requirement 无法让 TCC 正确匹配，故重打包后需重试。
    ///
    /// `tccutil` 拒绝从沙箱进程调用，所以这一步必须由 GUI App 自己发起；
    /// 从受沙箱限制的命令行环境调用会得到 77 / "not permitted from sandbox"。
    /// 返回 nil 表示已发起修复，非 nil 是可展示给用户的失败原因。
    ///
    /// ⚠️ 顺序与线程模型直接决定会不会把系统卡死（实测踩过，整机需强制重启）：
    /// 1. 先拆 CGEventTap 再复位 TCC。tccd 复位辅助功能条目时要重新枚举 AX
    ///    客户端，进程里还挂着事件 tap 时它会等本进程回应，而本进程又卡在等
    ///    `tccutil` 返回 —— 互锁后整机 UI 无响应。
    /// 2. `tccutil` 不能在主线程同步等待：它可能要数秒才返回，阻塞主线程会让
    ///    随后的授权弹窗无法出现，WindowServer 也跟着等。
    /// 3. 复位完成后再弹授权提示：两个 TCC 操作并发同样会互相卡住。
    static func repairAccessibility() async -> String? {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.mactools.app"
        // 1) 先拆事件 tap 与平滑时钟，保留 policy.enabled，授权回来后自动恢复。
        ScrollEngine.shared.teardownTap()
        // 2) 后台执行 tccutil，带超时兜底，主线程不阻塞。
        switch await runTCCReset(bundleID: bundleID) {
        case .success(let status):
            guard status == 0 else { return "tccutil exit \(status)" }
        case .failure(let failure):
            return failure.errorDescription ?? "tccutil 执行失败"
        }
        // 3) 复位完成后才提示授权，并让弹窗先出现再打开系统设置面板。
        promptAccessibility()
        try? await Task.sleep(nanoseconds: 800_000_000)
        openAccessibilitySettings()
        return nil
    }

    /// tccutil 失败原因（Result 的失败分支必须是 Error）。
    private enum TCCResetFailure: Error, LocalizedError {
        case message(String)
        var errorDescription: String? {
            if case .message(let text) = self { return text }
            return nil
        }
    }

    /// 后台执行 `tccutil reset`，15 秒未返回就终止它，绝不无限等待。
    private static func runTCCReset(bundleID: String) async -> Result<Int32, TCCResetFailure> {
        await withCheckedContinuation { continuation in
            let box = ResetBox(continuation)
            DispatchQueue.global(qos: .userInitiated).async {
                let task = Process()
                task.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
                task.arguments = ["reset", "Accessibility", bundleID]
                do {
                    try task.run()
                } catch {
                    box.finish(.failure(.message(error.localizedDescription)))
                    return
                }
                // 超时兜底：卡死的 tccutil 会和 tccd 互锁、拖住整个系统，必须杀掉。
                DispatchQueue.global().asyncAfter(deadline: .now() + 15) {
                    if task.isRunning { task.terminate() }
                }
                task.waitUntilExit()
                let status = task.terminationStatus
                if status == 0 {
                    box.finish(.success(status))
                } else {
                    box.finish(.failure(.message("tccutil exit \(status)")))
                }
            }
        }
    }

    /// 保证 continuation 只被 resume 一次（超时终止与正常结束可能撞车）。
    private final class ResetBox: @unchecked Sendable {
        private let lock = NSLock()
        private var resumed = false
        private let continuation: CheckedContinuation<Result<Int32, TCCResetFailure>, Never>

        init(_ continuation: CheckedContinuation<Result<Int32, TCCResetFailure>, Never>) {
            self.continuation = continuation
        }

        func finish(_ result: Result<Int32, TCCResetFailure>) {
            lock.lock(); defer { lock.unlock() }
            if resumed { return }
            resumed = true
            continuation.resume(returning: result)
        }
    }

    private static func open(_ string: String) {
        guard let url = URL(string: string) else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - 开机自启

    static var launchAtLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setLaunchAtLogin(_ enabled: Bool) async throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try await SMAppService.mainApp.unregister()
        }
    }
}
