import Foundation
import AppKit

/// 配套应用：MacTools 不捆绑它们，只检测是否已安装，提供打开 / 引导安装入口。
/// 新增一个配套 App 只需往 `all` 里加一行。
struct CompanionApp: Sendable, Identifiable {
    let id: String          // bundle id
    let name: String
    let subtitle: String
    let icon: String        // SF Symbol
    let repoURL: String

    var installed: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil
    }

    static let all: [CompanionApp] = [
        CompanionApp(
            id: "com.hwd.skillreader",
            name: "SkillReader",
            subtitle: "本地 skill 包阅读与管理",
            icon: "book.and.wrench",
            repoURL: "https://github.com/WD-Space/skill-reader/releases"
        ),
        CompanionApp(
            id: "com.aicleaner.app",
            name: "AI Mac Cleaner",
            subtitle: "智能磁盘清理与深度卸载",
            icon: "sparkles.rectangle.stack",
            repoURL: "https://github.com/WD-Space/AIMacCleaner/releases"
        )
    ]

    @MainActor
    static func open(_ app: CompanionApp) {
        let workspace = NSWorkspace.shared
        if let appURL = workspace.urlForApplication(withBundleIdentifier: app.id) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            workspace.openApplication(at: appURL,
                                      configuration: config,
                                      completionHandler: nil)
        } else if let url = URL(string: app.repoURL) {
            // 未安装：打开 GitHub Releases 引导下载。
            workspace.open(url)
        }
    }
}
