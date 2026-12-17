import Foundation
import SwiftUI
import AppKit

struct SettingsView: View {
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
