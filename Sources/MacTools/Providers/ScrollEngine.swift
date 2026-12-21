import Foundation
import CoreGraphics

/// 独立实现的鼠标滚轮方向调整。
///
/// 实现依据仅为 Apple 公开的 CoreGraphics / CGEventTap 文档与 SDK 头文件。
/// 缓动曲线、默认数值与界面文案均为本项目独立编写。
///
/// 关键正确性点：
/// - 用 `.cgSessionEventTap`（`kCGHIDEventTap` 非 root 返回 NULL），只需辅助功能授权；
/// - 用 `.defaultTap` 而非 `.listenOnly`（后者返回值被忽略，改不了事件）；
/// - 就地修改并返回**同一个** event + `passUnretained`（返回新 event 需 passRetained，
///   否则会被 over-release 崩溃）；
/// - Callback 挂在专用 Thread 的 CFRunLoop 上，只做纯数值取负，绝不触碰 MainActor/AppKit；
/// - 收到 tapDisabled 事件时重新启用，避免「用着用着失效」。
final class ScrollEngine: @unchecked Sendable {
    static let shared = ScrollEngine()

    private let smoother = ScrollSmoother()
    private let lock = NSLock()
    private var policy = ScrollPolicy()
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var thread: Thread?
    private var loop: CFRunLoop?
    private var starting = false
    private var installError: String?
    /// 由主线程写入（NSWorkspace 通知），C 回调线程只读，同一把锁保护。
    private var frontmostBundleId: String?

    private init() {}

    // MARK: - 对外

    func currentPolicy() -> ScrollPolicy {
        lock.lock(); defer { lock.unlock() }
        return policy
    }

    func isRunning() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return policy.enabled && port != nil
    }

    func lastError() -> String? {
        lock.lock(); defer { lock.unlock() }
        return installError
    }

    func replayedFrameCount() -> UInt64 {
        smoother.postedFrameCount()
    }

    /// 授权后重试：清掉上次的失败状态。
    func retry() {
        lock.lock(); defer { lock.unlock() }
        installError = nil
        starting = false
    }

    /// 返回 nil 表示成功；非 nil 是给用户看的授权/失败提示。
    @discardableResult
    func apply(_ newPolicy: ScrollPolicy) -> String? {
        lock.lock()
        policy = newPolicy
        let existing = port
        let inProgress = starting
        lock.unlock()

        if newPolicy.enabled {
            if newPolicy.smoothEnabled { smoother.start() } else { smoother.stop() }
            if let existing {
                CGEvent.tapEnable(tap: existing, enable: true)
                return nil
            }
            if inProgress { return nil }
            return ensureStarted()
        } else {
            smoother.stop()
            if let existing { CGEvent.tapEnable(tap: existing, enable: false) }
            return nil
        }
    }

    /// 主线程调用：记录前台 App，用于按 App 速率倍率查询。
    func setFrontmostBundleId(_ id: String?) {
        lock.lock(); frontmostBundleId = id; lock.unlock()
    }

    /// 完整拆卸：关闭滚动调整 / App 退出时必须让 tap 失效并结束专用线程，
    /// 否则 CGEventTap 会在后台常驻，且下次 apply 无法干净重建。
    func stop() {
        lock.lock(); policy.enabled = false; lock.unlock()
        teardownTap()
    }

    /// 只拆掉事件 tap 与平滑时钟，保留 `policy.enabled`。
    ///
    /// 重置辅助功能 TCC 条目前必须先调用它：tccd 复位时会重新枚举辅助功能
    /// 客户端，进程里还挂着 CGEventTap 时它会等本进程回应，而本进程又卡在
    /// 等 `tccutil` 返回 —— 互锁后整机 UI 无响应，只能强制重启。
    /// 保留 `enabled` 是为了让用户重新授权后滚动开关仍是打开状态。
    func teardownTap() {
        smoother.stop()
        lock.lock()
        let p = port, s = source, l = loop
        port = nil; source = nil; loop = nil; thread = nil
        starting = false; installError = nil
        lock.unlock()
        if let p {
            CGEvent.tapEnable(tap: p, enable: false)
            CFMachPortInvalidate(p)
        }
        if let s {
            CFRunLoopSourceInvalidate(s)
            if let l { CFRunLoopRemoveSource(l, s, .commonModes) }
        }
        if let l { CFRunLoopStop(l) }
    }

    // MARK: - 安装 tap

    private func ensureStarted() -> String? {
        lock.lock()
        if let e = installError, port == nil {
            lock.unlock()
            return e
        }
        if port != nil { lock.unlock(); return nil }
        starting = true
        lock.unlock()

        let mask: CGEventMask = 1 << CGEventType.scrollWheel.rawValue
        let info = Unmanaged.passUnretained(self).toOpaque()
        guard let created = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let engine = Unmanaged<ScrollEngine>.fromOpaque(userInfo).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    engine.reenable()
                    return Unmanaged.passUnretained(event)
                }
                guard type == .scrollWheel else { return Unmanaged.passUnretained(event) }
                // 自己重放的平滑帧：原样放行，避免二次处理与无限递归。
                if ScrollSmoother.isSynthetic(event) { return Unmanaged.passUnretained(event) }
                return engine.handle(event) ? Unmanaged.passUnretained(event) : nil
            },
            userInfo: info
        ) else {
            let message = L10n.t(
                "无法监听滚动事件。请在「系统设置 → 隐私与安全性 → 辅助功能」中勾选 MacTools，然后回到滚动工具页点「重新检查」。",
                "Cannot listen to scroll events. Enable MacTools in System Settings → Privacy → Accessibility, then tap Re-check on the scroll pane.")
            lock.lock(); installError = message; starting = false; lock.unlock()
            return message
        }

        // tap 的 callback 在「source 被加入的那个 CFRunLoop 所在线程」执行。
        // 挂主线程会让任何 UI 更新造成系统级输入延迟，甚至触发 tapDisabledByTimeout。
        let t = Thread { [weak self] in
            guard let self else { return }
            let runLoop = CFRunLoopGetCurrent()
            let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, created, 0)
            if let src { CFRunLoopAddSource(runLoop, src, .commonModes) }
            self.lock.lock()
            // 必须强持有 CFMachPort / source：头文件明确「释放 CFMachPortRef 即释放 tap」。
            self.port = created; self.source = src; self.loop = runLoop
            self.starting = false; self.installError = nil
            self.lock.unlock()
            CFRunLoopRun()
        }
        t.name = "com.mactools.scrolleventtap"
        t.stackSize = 512 * 1024
        lock.lock(); thread = t; lock.unlock()
        t.start()
        return nil
    }

    private func reenable() {
        lock.lock(); let p = port; lock.unlock()
        if let p { CGEvent.tapEnable(tap: p, enable: true) }
    }

    // MARK: - 事件改写（C 回调线程，禁止任何 AppKit / MainActor 调用）

    private static let axis1: [CGEventField] = [
        .scrollWheelEventDeltaAxis1,
        .scrollWheelEventPointDeltaAxis1,
        .scrollWheelEventFixedPtDeltaAxis1
    ]
    private static let axis2: [CGEventField] = [
        .scrollWheelEventDeltaAxis2,
        .scrollWheelEventPointDeltaAxis2,
        .scrollWheelEventFixedPtDeltaAxis2
    ]

    /// 查 App 速率倍率（有覆盖用它，否则用默认值）并钳制到安全区间。纯函数便于自检。
    static func speedRate(for bundleID: String?, in rates: [String: Double],
                          default: Double) -> Double {
        let raw = bundleID.flatMap { rates[$0] } ?? `default`
        return min(ScrollPolicy.maxSpeed, max(ScrollPolicy.minSpeed, raw))
    }

    /// 返回 true = 事件继续传递；false = 吞掉，由 ScrollSmoother 分帧重放。
    private func handle(_ event: CGEvent) -> Bool {
        lock.lock()
        let p = policy
        let front = frontmostBundleId
        lock.unlock()
        guard p.enabled else { return true }

        // 只处理传统鼠标滚轮（逐行事件）；触控板本身已是连续平滑手势，原样放行。
        let continuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
        guard !continuous else { return true }

        let rawFlags = event.flags.rawValue

        // 速率：App 单独设置优先，否则走全局默认值。
        let rate = Self.speedRate(for: front, in: p.appSpeedRates,
                                  default: p.defaultSpeed)
        let f1 = (p.invertVertical ? -1.0 : 1.0) * rate
        let f2 = rate

        // Chrome/Safari 读 pointDelta，部分 App 读 fixedPt(16.16)，六个字段都要改。
        let v1 = Self.axis1.map { event.getIntegerValueField($0) }
        let v2 = Self.axis2.map { event.getIntegerValueField($0) }
        let out1 = v1.map { Int64((Double($0) * f1).rounded()) }
        let out2 = v2.map { Int64((Double($0) * f2).rounded()) }

        // 平滑只处理传统鼠标滚轮（逐行事件）；触控板本身已是连续手势。
        // 两道保险：插值线程活着、位移非零。任一不满足就原样传递，
        // 绝不因自身 bug 让用户滚动完全失灵。
        if p.smoothEnabled, !continuous, smoother.isActive(),
           out1[0] != 0 || out2[0] != 0 {
            smoother.enqueue(dy: Double(out1[0]), dx: Double(out2[0]), flags: rawFlags)
            return false
        }
        for (i, f) in Self.axis1.enumerated() { event.setIntegerValueField(f, value: out1[i]) }
        for (i, f) in Self.axis2.enumerated() { event.setIntegerValueField(f, value: out2[i]) }
        return true
    }
}
