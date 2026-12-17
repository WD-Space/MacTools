import Foundation
import CoreGraphics
import CoreVideo

// MARK: - 事件重放

/// 把一次鼠标滚轮脉冲吞掉，按显示器刷新节奏重放为像素级滚动事件。
///
/// `CVDisplayLink` 与屏幕刷新对齐，累加器按真实帧间隔做指数衰减：
/// 快速连滚自然合并，不会堆积成长尾队列。合成帧保持鼠标滚轮语义
/// （`IsContinuous=0`，不带触控板 phase），确保各类应用都能正常响应。
///
/// 全部状态由 NSLock 保护；CVDisplayLink 回调线程不触碰 AppKit / MainActor。
final class ScrollSmoother: @unchecked Sendable {
    /// "MTSM" — 用于识别自己发出的事件（兜底走 session tap 时避免递归）。
    static let eventMarker: Int64 = 0x4D54_534D

    static func isSynthetic(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.eventSourceUserData) == eventMarker
    }

    /// 内部调好的固定参数，不暴露给用户：速率统一由 ScrollPolicy 的倍率控制。
    private enum Config {
        static let unit: Double = 16    // 一格滚轮的基准像素（相当于原 minStep 8 × gain 2）
        static let duration: Double = 0.28
    }

    /// 回调上下文：把代际与 owner 绑在一起，停止时释放，旧帧不会写到新时钟上。
    private final class ClockContext {
        unowned let owner: ScrollSmoother
        let token: UInt64
        init(owner: ScrollSmoother, token: UInt64) {
            self.owner = owner
            self.token = token
        }
    }

    private let lock = NSLock()
    /// 尚未送出的像素位移（保留符号，滚轮快滚时自然合并，不会堆积成长尾队列）。
    private var remainingY: Double = 0
    private var remainingX: Double = 0
    private var lastFlags: UInt64 = 0
    private var running = false
    private var token: UInt64 = 0
    private var lastTickNanos: UInt64 = 0
    /// 已投递的合成帧数，供 UI 诊断「事件被吞了但没重放」。
    private var postedFrames: UInt64 = 0

    func postedFrameCount() -> UInt64 {
        lock.lock(); defer { lock.unlock() }
        return postedFrames
    }

    private var link: CVDisplayLink?
    private var contextRef: Unmanaged<ClockContext>?
    private var fallbackTimer: DispatchSourceTimer?

    func isActive() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return running
    }

    /// 累加一次滚动位移，返回新的剩余量。纯函数便于自检。
    ///
    /// 同向累加惯性；**反向立即丢弃旧惯性**——否则往回滚时要先把反方向的
    /// 余量抵消完才转向，手感发粘（Mos 的 ScrollPoster 也是反向即清零）。
    static func accumulate(current: Double, incoming: Double, limit: Double = 2000) -> Double {
        if current != 0, (current > 0) != (incoming > 0) {
            return max(-limit, min(limit, incoming))
        }
        return max(-limit, min(limit, current + incoming))
    }

    /// 在 CGEventTap 回调线程调用，只做纯计算与累加，绝不触碰 AppKit。
    /// dy / dx 是**已完成方向与轴向处理**的行数位移。
    func enqueue(dy: Double, dx: Double, flags: UInt64) {
        guard dy != 0 || dx != 0 else { return }
        lock.lock()
        remainingY = Self.accumulate(current: remainingY, incoming: dy * Config.unit)
        remainingX = Self.accumulate(current: remainingX, incoming: dx * Config.unit)
        lastFlags = flags
        lock.unlock()
    }

    // MARK: 帧时钟

    func start() {
        lock.lock()
        if running { lock.unlock(); return }
        running = true
        token += 1
        let current = token
        lastTickNanos = 0
        lock.unlock()

        var created: CVDisplayLink?
        let status = CVDisplayLinkCreateWithActiveCGDisplays(&created)
        guard status == kCVReturnSuccess, let displayLink = created else {
            startFallback(token: current)
            return
        }

        let context = ClockContext(owner: self, token: current)
        let ref = Unmanaged.passRetained(context)
        CVDisplayLinkSetOutputCallback(displayLink, { _, _, _, _, _, userInfo in
            guard let userInfo else { return kCVReturnSuccess }
            let ctx = Unmanaged<ClockContext>.fromOpaque(userInfo).takeUnretainedValue()
            ctx.owner.tick(token: ctx.token)
            return kCVReturnSuccess
        }, ref.toOpaque())

        lock.lock()
        link = displayLink
        contextRef = ref
        lock.unlock()
        _ = CVDisplayLinkStart(displayLink)
    }

    /// 极端情况下（无活动显示器）退化为 120Hz 定时源，仍然按时间推进。
    private func startFallback(token current: UInt64) {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(
            label: "com.mactools.scrollclock.fallback", qos: .userInteractive))
        timer.schedule(deadline: .now(), repeating: .milliseconds(8))
        timer.setEventHandler { [weak self] in self?.tick(token: current) }
        lock.lock()
        fallbackTimer = timer
        lock.unlock()
        timer.resume()
    }

    func stop() {
        lock.lock()
        running = false
        remainingY = 0
        remainingX = 0
        let oldLink = link
        let oldContext = contextRef
        let oldTimer = fallbackTimer
        link = nil
        contextRef = nil
        fallbackTimer = nil
        lock.unlock()

        if let oldLink {
            CVDisplayLinkStop(oldLink)
            // CVDisplayLinkCreateWithActiveCGDisplays 遵循 Create Rule：
            // 必须 Release，否则每次「关闭平滑→再开启」都泄漏一个显示链接。
            CVDisplayLinkRelease(oldLink)
        }
        oldTimer?.cancel()
        if let oldContext { oldContext.release() }
    }

    // MARK: 出帧

    private func tick(token: UInt64) {
        lock.lock()
        guard running, token == self.token else { lock.unlock(); return }

        let now = DispatchTime.now().uptimeNanoseconds
        let dt = lastTickNanos == 0 ? 1.0 / 60.0
                                   : Double(now - lastTickNanos) / 1_000_000_000.0
        lastTickNanos = now

        // 指数衰减：时间常数固定，按真实帧间隔推进，60/120Hz 手感一致。
        let tau = Config.duration / 3.0
        let alpha = 1.0 - exp(-max(0.001, min(dt, 0.1)) / tau)

        let y = remainingY
        let x = remainingX
        let (stepY, nextY) = Self.step(for: y, alpha: alpha)
        let (stepX, nextX) = Self.step(for: x, alpha: alpha)
        remainingY = nextY
        remainingX = nextX

        let moved = stepY != 0 || stepX != 0
        let outFlags = lastFlags
        lock.unlock()

        // 保持「鼠标滚轮」语义：写像素位移但不带触控板 phase。
        // 早先给合成帧加 phase / IsContinuous=1 会被不少应用当成不完整手势直接丢弃，
        // 而原事件已被吞掉，于是表现为「开关开着却完全滚不动」。
        if moved {
            post(pxY: stepY, pxX: stepX, flags: outFlags)
        }
    }

    /// 按剩余量取一个整数像素步长；剩余不足 1px 时一次性补齐，保证总量守恒。
    private static func step(for remaining: Double, alpha: Double) -> (Int, Double) {
        guard remaining != 0 else { return (0, 0) }
        let sign: Double = remaining > 0 ? 1 : -1
        let magnitude = abs(remaining)
        var pixels = magnitude * alpha
        if pixels < 1 { pixels = 1 }
        pixels = min(pixels, magnitude)
        let whole = max(1, Int(pixels.rounded(.toNearestOrAwayFromZero)))
        var next = remaining - sign * Double(whole)
        if sign > 0, next < 0 { next = 0 }
        if sign < 0, next > 0 { next = 0 }
        return (Int(sign) * whole, next)
    }

    private func post(pxY: Int, pxX: Int, flags: UInt64) {
        guard let event = CGEvent(
            scrollWheelEvent2Source: nil,
            units: .pixel,
            wheelCount: 2,
            wheel1: Int32(clamping: pxY),
            wheel2: Int32(clamping: pxX),
            wheel3: 0
        ) else { return }
        event.flags = CGEventFlags(rawValue: flags)
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 0)
        event.setIntegerValueField(.eventSourceUserData, value: Self.eventMarker)
        event.post(tap: .cgSessionEventTap)
        lock.lock(); postedFrames &+= 1; lock.unlock()
    }
}
