import Foundation
import SwiftUI
import AppKit

private struct RunningApp: Identifiable, Hashable {
    let id: String
    let name: String
    let icon: NSImage?
}

struct ScrollToolView: View {
    @EnvironmentObject private var state: AppState
    @State private var policy = ScrollTool.current
    @State private var log = ""
    @State private var tab = 0
    @State private var granted = PermissionCenter.accessibilityGranted
    @State private var tapRunning = ScrollEngine.shared.isRunning()
    @State private var repairMessage: String?
    @State private var runningApps: [RunningApp] = []
    @State private var pickedRateAppID = ""
    @State private var manualRateBundleID = ""
    @State private var rateInput = "0.5"
    @State private var frameCount: UInt64 = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ToolHeader(title: ToolID.scroll.name, subtitle: ToolID.scroll.summary,
                           icon: ToolID.scroll.icon, color: Theme.toolColor(.scroll),
                           status: tapRunning ? L10n.t("生效中", "Active") : L10n.t("未生效", "Inactive"),
                           statusColor: tapRunning ? .green : .orange)

                HStack(spacing: 14) {
                    Image(systemName: "waveform")
                        .font(.title3)
                        .foregroundStyle(Theme.toolColor(.scroll))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("已重放 \(frameCount) 帧", "\(frameCount) frames replayed"))
                            .font(.callout.weight(.semibold))
                        Text(L10n.t("滚动时数字会增长，可用于确认事件正在生效。",
                                    "The number grows as you scroll, confirming events are flowing."))
                            .font(.caption2).foregroundStyle(Theme.subtle)
                    }
                    Spacer()
                    Button(L10n.t("刷新", "Refresh")) { refreshStatus() }
                        .controlSize(.small)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 14)
                    .stroke(Theme.toolColor(.scroll).opacity(0.16), lineWidth: 1))

                if !granted {
                    Card(accent: .orange) {
                        HStack(spacing: 12) {
                            Image(systemName: "exclamationmark.shield").font(.title2).foregroundStyle(.orange)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.t("需要「辅助功能」授权", "Accessibility access required"))
                                    .font(.callout.weight(.semibold))
                                Text(L10n.t("授权后才能调整滚动事件。不会记录任何按键内容。",
                                            "Required to adjust scroll events. No keystrokes are recorded."))
                                    .font(.caption).foregroundStyle(Theme.subtle)
                            }
                            Spacer()
                            Button(L10n.t("一键修复授权", "Fix Authorization")) {
                                Task { @MainActor in
                                    repairMessage = await PermissionCenter.repairAccessibility()
                                    ScrollEngine.shared.retry()
                                }
                            }.buttonStyle(.borderedProminent)
                            Button(L10n.t("重新检查", "Re-check")) { refreshStatus() }
                        }
                        if let repairMessage {
                            Text(L10n.t("修复未能发起：", "Could not start repair: ") + repairMessage)
                                .font(.caption).foregroundStyle(.red)
                        }
                    }
                }

                Picker("", selection: $tab) {
                    Label(L10n.t("基本设置", "General"), systemImage: "slider.horizontal.3").tag(0)
                    Label(L10n.t("App 速率", "App Speed"), systemImage: "speedometer").tag(1)
                }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 460)

                switch tab {
                case 1: appSpeedCard
                default: generalCard
                }

                HStack {
                    Button(L10n.t("恢复全部默认", "Restore Defaults")) {
                        ScrollTool.reset()
                        policy = ScrollTool.current
                        refreshStatus()
                    }.controlSize(.small)
                    Spacer()
                }
                if !log.isEmpty {
                    LogView(text: log)
                }
            }
            .padding(24)
        }
        .onAppear {
            policy = ScrollTool.current
            refreshRunningApps()
            refreshStatus()
        }
        .onReceive(NotificationCenter.default.publisher(
            for: NSApplication.didBecomeActiveNotification)) { _ in refreshStatus() }
    }

    private func refreshStatus() {
        let nowGranted = PermissionCenter.accessibilityGranted
        let running = ScrollEngine.shared.isRunning()
        granted = nowGranted
        tapRunning = running
        frameCount = ScrollEngine.shared.replayedFrameCount()
        repairMessage = nil
        guard nowGranted, policy.enabled, !running else { return }
        ScrollEngine.shared.retry()
        apply()
    }

    private var generalCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Toggle(isOn: Binding(get: { policy.enabled },
                                     set: { policy.enabled = $0; apply() })) {
                    Text(L10n.t("启用滚轮调整", "Enable scroll adjustment"))
                        .font(.callout.weight(.semibold))
                }.toggleStyle(.switch)

                Toggle(L10n.t("翻转滚动方向", "Invert scroll direction"), isOn: Binding(
                    get: { policy.invertVertical }, set: { policy.invertVertical = $0; apply() }))

                Divider()
                Toggle(isOn: Binding(get: { policy.smoothEnabled },
                                     set: { policy.smoothEnabled = $0; apply() })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("平滑滚动", "Smooth scrolling")).font(.callout.weight(.semibold))
                        Text(L10n.t("按屏幕刷新逐帧输出连续像素滚动，快速连滚自然合并。",
                                    "Frame-synced continuous pixel scrolling; fast wheel spins merge naturally."))
                            .font(.caption).foregroundStyle(Theme.subtle)
                    }
                }

                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.t("默认滚动速度", "Default scroll speed"))
                            .font(.callout.weight(.semibold))
                        Spacer()
                        Text(String(format: "%.2f×", policy.defaultSpeed))
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(Theme.accent)
                    }
                    Slider(value: Binding(
                        get: { policy.defaultSpeed },
                        set: { policy.defaultSpeed = $0; apply() }
                    ), in: 0.25...3.0, step: 0.05)
                    Text(L10n.t("没单独设置的 App 都用这个速度。想给某个 App 单独调，去「App 速率」。",
                                "Apps without a specific setting use this speed. For per-app tuning, open App Speed."))
                        .font(.caption).foregroundStyle(Theme.subtle)
                }
            }
        }
    }

    private var appSpeedCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                SectionTitle(L10n.t("为每个 App 单独设定滚动快慢", "Set scroll speed per app"),
                             L10n.t("没在这里设置的 App 都用「基本设置」里的默认速度。调低更慢更细腻，调高更快。微信聊天等自绘列表建议调低。",
                                    "Apps not listed here use the default speed from General. Lower = slower and finer, higher = faster. Self-drawn lists like WeChat chats benefit from a lower value."),
                             systemImage: "speedometer", iconColor: Theme.toolColor(.scroll))

                Text(L10n.t("常用预设", "Quick presets")).font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondary)
                HStack(spacing: 10) {
                    presetButton(L10n.t("微信聊天 0.5×", "WeChat 0.5×"),
                                 "com.tencent.xinWeChat", 0.5, "message.fill")
                    presetButton(L10n.t("微信聊天 0.3×", "WeChat 0.3×"),
                                 "com.tencent.xinWeChat", 0.3, "message.fill")
                }

                Divider()

                Text(L10n.t("已设置的 App", "Configured apps")).font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondary)
                if policy.appSpeedRates.isEmpty {
                    Text(L10n.t("还没有单独设置，所有 App 都用默认速度。", "Nothing set yet — all apps use the default speed."))
                        .font(.caption).foregroundStyle(Theme.subtle)
                } else {
                    ForEach(policy.appSpeedRates.keys.sorted(), id: \.self) { id in
                        speedRow(id: id, rate: policy.appSpeedRates[id] ?? 1)
                        Divider()
                    }
                }

                Divider()

                Text(L10n.t("添加或修改", "Add or change")).font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondary)
                HStack(spacing: 10) {
                    Picker("", selection: $pickedRateAppID) {
                        Text(L10n.t("从运行中的 App 选择…", "Choose a running app…")).tag("")
                        ForEach(runningApps) { Text($0.name).tag($0.id) }
                    }.labelsHidden().frame(maxWidth: 220)
                    Button(L10n.t("刷新列表", "Refresh")) { refreshRunningApps() }
                        .controlSize(.small)
                }
                HStack(spacing: 10) {
                    TextField(L10n.t("或手动输入 Bundle ID", "Or enter a bundle ID"), text: $manualRateBundleID)
                        .textFieldStyle(.roundedBorder)
                    TextField("0.5", text: $rateInput)
                        .textFieldStyle(.roundedBorder).frame(width: 60)
                    Text("×").foregroundStyle(Theme.subtle)
                    Button(L10n.t("应用", "Apply")) {
                        let picked = pickedRateAppID.isEmpty
                            ? manualRateBundleID.trimmingCharacters(in: .whitespaces)
                            : pickedRateAppID
                        setRate(picked, Double(rateInput))
                        pickedRateAppID = ""
                        manualRateBundleID = ""
                    }.disabled(Double(rateInput) == nil ||
                               (pickedRateAppID.isEmpty && manualRateBundleID.trimmingCharacters(in: .whitespaces).isEmpty))
                }
            }
        }
    }

    private func presetButton(_ title: String, _ id: String, _ rate: Double, _ icon: String) -> some View {
        Button {
            setRate(id, rate)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(title)
                if policy.appSpeedRates[id] == rate {
                    Image(systemName: "checkmark").foregroundStyle(.green)
                }
            }
            .font(.caption)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private func speedRow(id: String, rate: Double) -> some View {
        HStack(spacing: 10) {
            if let icon = runningApps.first(where: { $0.id == id })?.icon {
                Image(nsImage: icon).resizable().frame(width: 26, height: 26)
            } else {
                Image(systemName: "app.badge")
                    .foregroundStyle(Theme.accent).frame(width: 26, height: 26)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(runningApps.first(where: { $0.id == id })?.name ?? id).font(.callout)
                Text(id).font(.caption2).foregroundStyle(Theme.subtle)
            }
            Spacer()
            Stepper(value: Binding(
                get: { rate },
                set: { setRate(id, $0) }
            ), in: 0.25...3.0, step: 0.05) {
                Text(String(format: "%.2f×", rate))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 52, alignment: .trailing)
            }
            Button(role: .destructive) { removeRate(id) } label: {
                Image(systemName: "trash")
            }.buttonStyle(.borderless)
        }
    }

    private func refreshRunningApps() {
        let own = Bundle.main.bundleIdentifier
        runningApps = NSWorkspace.shared.runningApplications
            .filter { $0.bundleIdentifier != nil && $0.bundleIdentifier != own }
            .compactMap { app -> RunningApp? in
                guard let id = app.bundleIdentifier else { return nil }
                return RunningApp(id: id, name: app.localizedName ?? id, icon: app.icon)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func setRate(_ id: String, _ raw: Double?) {
        guard !id.isEmpty, id.contains("."), !id.contains("/"),
              let rate = raw else { return }
        let clamped = min(3.0, max(0.25, rate))
        if abs(clamped - 1.0) < 0.001 {
            policy.appSpeedRates.removeValue(forKey: id)
        } else {
            policy.appSpeedRates[id] = clamped
        }
        apply()
    }

    private func removeRate(_ id: String) {
        policy.appSpeedRates.removeValue(forKey: id)
        apply()
    }

    private func apply() {
        log = ScrollTool.apply(policy) ?? ""
        granted = PermissionCenter.accessibilityGranted
        tapRunning = ScrollEngine.shared.isRunning()
    }
}
