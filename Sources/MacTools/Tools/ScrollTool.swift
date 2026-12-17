import Foundation

/// 鼠标滚动工具：策略持久化 + 交给宿主独占的 CGEventTap 引擎执行。
enum ScrollTool {
    private static let key = "MacTools.ScrollPolicy"
    private static let migrationKey = "MacTools.SmoothMigrationV2"

    static var current: ScrollPolicy {
        guard let json = UserDefaults.standard.string(forKey: key),
              let data = json.data(using: .utf8),
              let policy = try? JSONDecoder().decode(ScrollPolicy.self, from: data) else {
            return .defaults
        }
        return policy
    }

    static func apply(_ policy: ScrollPolicy) -> String? {
        if let data = try? JSONEncoder().encode(policy),
           let json = String(data: data, encoding: .utf8) {
            UserDefaults.standard.set(json, forKey: key)
        }
        return ScrollEngine.shared.apply(policy)
    }

    /// 启动时恢复。一次性把旧存档的平滑滚动切到新引擎默认值，用户之后可自行关掉。
    static func restore() {
        var policy = current
        guard policy.enabled else { return }
        if !UserDefaults.standard.bool(forKey: migrationKey) {
            policy.smoothEnabled = true
            UserDefaults.standard.set(true, forKey: migrationKey)
            if let data = try? JSONEncoder().encode(policy),
               let json = String(data: data, encoding: .utf8) {
                UserDefaults.standard.set(json, forKey: key)
            }
        }
        _ = ScrollEngine.shared.apply(policy)
    }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: key)
        UserDefaults.standard.removeObject(forKey: migrationKey)
        _ = ScrollEngine.shared.apply(ScrollPolicy())
    }
}
