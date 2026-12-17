import Foundation
import SwiftUI
import AppKit

struct MainView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Theme.accentGradient)
                        Image(systemName: "wrench.and.screwdriver.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 30, height: 30)
                    Text("MacTools").font(.system(size: 15, weight: .bold, design: .rounded))
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 18)
                .padding(.bottom, 14)

                List(selection: $state.selection) {
                    Section(L10n.t("工具", "Tools")) {
                        ForEach(ToolID.allCases) { tool in
                            Label {
                                Text(tool.name)
                            } icon: {
                                Image(systemName: tool.icon)
                                    .foregroundStyle(Theme.toolColor(tool))
                            }
                            .tag(SidebarItem.tool(tool))
                        }
                    }
                    Section(L10n.t("系统", "System")) {
                        Label(L10n.t("配套应用", "Companion Apps"), systemImage: "square.stack.3d.up")
                            .tag(SidebarItem.companions)
                        Label(L10n.t("设置", "Settings"), systemImage: "gearshape")
                            .tag(SidebarItem.settings)
                        Label(L10n.t("关于", "About"), systemImage: "info.circle")
                            .tag(SidebarItem.about)
                    }
                }
                .listStyle(.sidebar)
            }
            .frame(minWidth: 180)
        } detail: {
            Group {
                switch state.selection ?? .initial {
                case .tool(let tool): view(for: tool)
                case .companions: CompanionAppsView()
                case .settings: SettingsView()
                case .about: AboutView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .transition(.opacity.combined(with: .move(edge: .top)))
            .animation(.easeOut(duration: 0.22), value: state.selection)
        }
        .navigationTitle(navigationTitle)
        .frame(minWidth: 820, minHeight: 560)
        .alert(L10n.t("出错了", "Something went wrong"), isPresented: Binding(
            get: { state.errorMessage != nil }, set: { if !$0 { state.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(state.errorMessage ?? "") }
    }

    @ViewBuilder
    private func view(for tool: ToolID) -> some View {
        switch tool {
        case .scroll: ScrollToolView().environmentObject(state)
        case .archive: ArchiveToolView().environmentObject(state)
        case .newfile: NewFileToolView().environmentObject(state)
        }
    }

    private var navigationTitle: String {
        switch state.selection ?? .initial {
        case .tool(let tool): return tool.name
        case .companions: return L10n.t("配套应用", "Companion Apps")
        case .settings: return L10n.t("设置", "Settings")
        case .about: return L10n.t("关于", "About")
        }
    }
}

// MARK: - 设置

private struct SettingsView: View {
    @EnvironmentObject private var state: AppState
    @State private var extensionEnabled = false
    @State private var extensionStatus = ""
    @State private var extensionMessage = ""
    @State private var launchAtLogin = PermissionCenter.launchAtLogin
    @State private var hideStatusIcon = AppPreferences.hideStatusIcon
    @State private var accessibilityGranted = PermissionCenter.accessibilityGranted

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    AccentIcon(systemImage: "gearshape.fill", color: Theme.accent, size: 48, filled: true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.t("设置", "Settings"))
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                        Text(L10n.t("权限、通用与右键菜单", "Permissions, general and right-click menu"))
                            .font(.callout).foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 4)

                Card(accent: accessibilityGranted ? .green : .orange) {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(L10n.t("权限", "Permissions"),
                                     L10n.t("只有滚动调整需要辅助功能授权，其余工具不需要。",
                                            "Only scroll adjustment needs Accessibility access."),
                                     systemImage: "hand.raised", iconColor: .orange)
                        HStack(spacing: 12) {
                            Image(systemName: "hand.raised").font(.title2)
                                .foregroundStyle(accessibilityGranted ? .green : .orange)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(L10n.t("辅助功能", "Accessibility")).font(.callout.weight(.semibold))
                                Text(L10n.t("用于接管鼠标滚轮事件，不记录任何按键内容。",
                                            "Used to intercept wheel events; no keystrokes are recorded."))
                                    .font(.caption).foregroundStyle(Theme.subtle)
                            }
                            Spacer()
                            StatusPill(text: accessibilityGranted
                                       ? L10n.t("已授权", "Granted") : L10n.t("未授权", "Not granted"),
                                       color: accessibilityGranted ? .green : .orange)
                        }
                        HStack(spacing: 10) {
                            Button(L10n.t("一键修复授权", "Fix Authorization")) {
                                Task { @MainActor in
                                    _ = await PermissionCenter.repairAccessibility()
                                    ScrollEngine.shared.retry()
                                    state.permissionTick += 1
                                    accessibilityGranted = PermissionCenter.accessibilityGranted
                                }
                            }.buttonStyle(.borderedProminent)
                            Button(L10n.t("打开系统设置", "Open System Settings")) {
                                PermissionCenter.openAccessibilitySettings()
                            }
                            Button(L10n.t("重新检查", "Re-check")) {
                                accessibilityGranted = PermissionCenter.accessibilityGranted
                                ScrollEngine.shared.retry()
                            }
                        }
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(L10n.t("通用", "General"), nil, systemImage: "gearshape", iconColor: .blue)
                        Toggle(L10n.t("开机自动启动", "Launch at login"), isOn: $launchAtLogin)
                            .onChange(of: launchAtLogin) { _, value in
                                Task { try? await PermissionCenter.setLaunchAtLogin(value) }
                            }
                        Toggle(L10n.t("隐藏菜单栏图标", "Hide menu bar icon"), isOn: $hideStatusIcon)
                            .onChange(of: hideStatusIcon) { _, value in
                                AppPreferences.hideStatusIcon = value
                                NotificationCenter.default.post(
                                    name: .macToolsStatusIconVisibilityChanged,
                                    object: nil, userInfo: ["hidden": value])
                            }
                        Text(L10n.t("隐藏后可从 Dock 图标重新打开主窗口。",
                                    "Reopen the main window from the Dock icon when hidden."))
                            .font(.caption).foregroundStyle(Theme.subtle)
                    }
                }

                Card(accent: .blue) {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(L10n.t("访达右键新建文件", "Finder right-click"),
                                     L10n.t("扩展只提供菜单，文件仍由 MacTools 写入当前文件夹。",
                                            "The extension only supplies the menu; MacTools writes the file."),
                                     systemImage: "mouse.rightclick", iconColor: Theme.toolColor(.newfile))
                        StatusPill(text: extensionEnabled
                                   ? L10n.t("扩展已启用", "Extension enabled")
                                   : (extensionStatus.isEmpty
                                      ? L10n.t("未注册", "Not registered")
                                      : L10n.t("已安装未启用", "Installed, disabled")),
                                   color: extensionEnabled ? .green : .orange)
                        if !extensionStatus.isEmpty {
                            Text(extensionStatus)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(Theme.subtle)
                                .lineLimit(2)
                        }
                        if !extensionMessage.isEmpty {
                            Text(extensionMessage).font(.caption).foregroundStyle(Theme.secondary)
                        }
                        Text(L10n.t("首次使用或 App 升级后点「一键注册并启用」。若仍不出现，到系统设置 → 通用 → 登录项与扩展 → 访达扩展里勾选 MacToolsFinder。启用后右键文件夹空白处即可新建文件。",
                                    "Click Enable on first use or after an app update. If the menu is still missing, enable MacToolsFinder under System Settings → General → Login Items & Extensions → Finder Extensions. Then right-click a folder background."))
                            .font(.caption).foregroundStyle(Theme.subtle)
                        HStack(spacing: 10) {
                            Button(L10n.t("一键注册并启用", "Register & Enable")) {
                                Task.detached {
                                    let message = FinderExtensionSupport.install()
                                    await MainActor.run {
                                        extensionMessage = message
                                        checkExtension()
                                    }
                                }
                            }.buttonStyle(.borderedProminent)
                            Button(L10n.t("打开扩展设置", "Open Extensions Settings")) {
                                FinderExtensionSupport.openExtensionsSettings()
                            }
                            Button(L10n.t("重新检查", "Re-check")) { checkExtension() }
                        }
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(L10n.t("新建文件快捷入口", "New File shortcuts"),
                                     L10n.t("不依赖任何系统扩展，App 运行即可用。",
                                            "No system extension needed; works whenever the app runs."),
                                     systemImage: "command", iconColor: .purple)
                        HStack(spacing: 10) {
                            Button(L10n.t("打开模板面板…", "Open template panel…")) {
                                NewFilePanelLauncher.launch()
                            }.buttonStyle(.borderedProminent)
                            Text("⌃⌥⌘N").font(.system(.caption, design: .monospaced))
                            Spacer()
                        }
                        Text(L10n.t("也可以右键 Dock 上的 MacTools 图标，或点菜单栏扳手图标。",
                                    "Right-click the MacTools Dock icon or use the menu bar icon as well."))
                            .font(.caption).foregroundStyle(Theme.subtle)
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        SectionTitle(L10n.t("版本", "Version"))
                        Text("MacTools \(AppVersion.display) · build \(HostBuild.current)").font(.callout)
                        Text(L10n.t("MIT 许可 · 零第三方依赖 · 不下载任何二进制。",
                                    "MIT licensed · zero third-party dependencies · no binary downloads."))
                            .font(.caption).foregroundStyle(Theme.subtle)
                    }
                }
            }
            .padding(28)
            .onAppear { checkExtension() }
        }
    }

    private func checkExtension() {
        Task.detached {
            let enabled = FinderExtensionSupport.isEnabled()
            let status = FinderExtensionSupport.status()
            await MainActor.run {
                extensionEnabled = enabled
                extensionStatus = status
            }
        }
    }
}

// MARK: - 关于

private struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Theme.accentGradient)
                        Image(systemName: "wrench.and.screwdriver.fill")
                            .font(.system(size: 40, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 88, height: 88)
                    .shadow(color: Theme.accent.opacity(0.3), radius: 16, y: 6)
                    Text("MacTools").font(.system(size: 30, weight: .bold, design: .rounded))
                    Text(L10n.t("常用 Mac 工具，直接内置。", "Everyday Mac tools, built in."))
                        .font(.callout).foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 32)

                HStack(spacing: 14) {
                    AboutStat(value: "\(ToolID.allCases.count)", label: L10n.t("内置工具", "Tools"))
                    AboutStat(value: "0", label: L10n.t("第三方依赖", "Dependencies"))
                    AboutStat(value: "0", label: L10n.t("下载内容", "Downloads"))
                }

                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(L10n.t("关于这个应用", "About"), nil, systemImage: "info.circle")
                        Text(L10n.t("滚动方向、新建文件、解压压缩，都是 App 自带能力，不需要下载任何命令行工具。",
                                    "Scroll direction, new file and archive are built in. No command-line tools are downloaded."))
                            .font(.callout).foregroundStyle(Theme.secondary)
                        Text(L10n.t("MIT。第三方许可证见 THIRD_PARTY_LICENSES/。",
                                    "MIT. Third-party licenses live in THIRD_PARTY_LICENSES/."))
                            .font(.caption).foregroundStyle(Theme.subtle)
                    }
                }
            }
            .padding(28)
        }
    }
}

private struct AboutStat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.accent)
            Text(label).font(.caption2).foregroundStyle(Theme.subtle)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.separator.opacity(0.5)))
    }
}
