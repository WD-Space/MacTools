import Foundation
import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject private var state: AppState
    @State private var launchAtLogin = PermissionCenter.launchAtLogin
    @State private var hideStatusIcon = AppPreferences.hideStatusIcon
    @State private var hideDockIcon = AppPreferences.hideDockIcon
    @State private var accessibilityGranted = PermissionCenter.accessibilityGranted

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    AccentIcon(systemImage: "gearshape.fill", color: Theme.accent, size: 48, filled: true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.t("设置", "Settings"))
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                        Text(L10n.t("权限与通用", "Permissions and general"))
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
                                if value, AppPreferences.hideDockIcon {
                                    AppPreferences.hideDockIcon = false
                                    hideDockIcon = false
                                }
                                NotificationCenter.default.post(
                                    name: .macToolsStatusIconVisibilityChanged,
                                    object: nil, userInfo: ["hidden": value])
                            }
                        Toggle(L10n.t("隐藏程序坞图标", "Hide Dock icon"), isOn: $hideDockIcon)
                            .onChange(of: hideDockIcon) { _, value in
                                AppPreferences.hideDockIcon = value
                                if value, AppPreferences.hideStatusIcon {
                                    AppPreferences.hideStatusIcon = false
                                    hideStatusIcon = false
                                    NotificationCenter.default.post(
                                        name: .macToolsStatusIconVisibilityChanged,
                                        object: nil, userInfo: ["hidden": false])
                                }
                                NotificationCenter.default.post(
                                    name: .macToolsDockIconVisibilityChanged, object: nil)
                            }
                        Text(L10n.t("两项至少保留一个，避免隐藏后无法重新打开主窗口。",
                                    "At least one entry stays visible so you can reopen the main window."))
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
        }
    }
}
