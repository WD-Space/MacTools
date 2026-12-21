import Foundation
import SwiftUI
import AppKit

struct SettingsView: View {
    @State private var launchAtLogin = PermissionCenter.launchAtLogin
    @State private var hideStatusIcon = AppPreferences.hideStatusIcon
    @State private var hideDockIcon = AppPreferences.hideDockIcon

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    AccentIcon(systemImage: "gearshape.fill", color: Theme.accent, size: 48, filled: true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.t("设置", "Settings"))
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                        Text(L10n.t("通用", "General"))
                            .font(.callout).foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 4)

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
                                    NotificationCenter.default.post(
                                        name: .macToolsDockIconVisibilityChanged,
                                        object: nil, userInfo: ["activate": true])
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
                                    name: .macToolsDockIconVisibilityChanged, object: nil,
                                    userInfo: value ? nil : ["activate": true])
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
