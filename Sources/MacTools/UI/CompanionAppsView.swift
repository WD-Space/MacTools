import Foundation
import SwiftUI
import AppKit

/// 配套应用页：检测本机是否已安装兄弟 App，提供打开 / 引导安装入口。
/// 不捆绑、不下载任何 App，全部交给用户在本机或 GitHub 完成。
struct CompanionAppsView: View {
    private let apps = CompanionApp.all
    @State private var installed: [String: Bool] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    AccentIcon(systemImage: "square.stack.3d.up.fill",
                               color: Theme.toolColor(.newfile), size: 48, filled: true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.t("配套应用", "Companion Apps"))
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                        Text(L10n.t("同一作者的其他 Mac 工具。已安装可直接打开，未安装引导到 GitHub 下载。",
                                    "Other Mac tools by the same author. Open installed apps, or get guided to GitHub for downloads."))
                            .font(.callout).foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 4)

                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionTitle(L10n.t("可直接打开", "Ready to launch"),
                                     L10n.t("MacTools 不捆绑这些应用，只检测本机是否已安装。打开不需要任何额外授权。",
                                            "MacTools does not bundle these apps; it only checks whether they are installed. No extra permission needed to launch."),
                                     systemImage: "app.badge.checkmark",
                                     iconColor: Theme.toolColor(.newfile))

                        ForEach(apps) { app in
                            companionRow(app, isInstalled: installed[app.id] ?? false)
                            Divider()
                        }
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle(L10n.t("想加入更多？", "Want more?"), nil,
                                     systemImage: "plus.circle", iconColor: Theme.accent)
                        Text(L10n.t("这些是独立应用，需要你自行下载安装。源文件在 GitHub，MIT 许可。",
                                    "These are standalone apps you install yourself. Source is on GitHub under MIT."))
                            .font(.caption).foregroundStyle(Theme.subtle)
                    }
                }
            }
            .padding(28)
        }
        .onAppear { refresh() }
        .onReceive(NotificationCenter.default.publisher(
            for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private func companionRow(_ app: CompanionApp, isInstalled: Bool) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.toolColor(.newfile).opacity(isInstalled ? 0.16 : 0.08))
                Image(systemName: app.icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isInstalled ? Theme.toolColor(.newfile) : Theme.subtle)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(app.name).font(.callout.weight(.semibold))
                Text(app.subtitle).font(.caption).foregroundStyle(Theme.secondary)
                Text(app.id).font(.caption2).foregroundStyle(Theme.subtle)
            }
            Spacer()
            StatusPill(text: isInstalled
                       ? L10n.t("已安装", "Installed") : L10n.t("未安装", "Not installed"),
                       color: isInstalled ? .green : .orange)
            Button(isInstalled
                   ? L10n.t("打开", "Open") : L10n.t("去安装", "Get it")) {
                CompanionApp.open(app)
                refresh()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
    }

    private func refresh() {
        var next: [String: Bool] = [:]
        for app in apps { next[app.id] = app.installed }
        installed = next
    }
}
