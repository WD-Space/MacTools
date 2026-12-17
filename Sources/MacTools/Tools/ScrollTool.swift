import Foundation

/// 鼠标滚动工具：策略持久化 + 交给宿主独占的 CGEventTap 引擎执行。
enum ScrollTool {
    private static let key = "MacTools.ScrollPolicy"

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

    /// 启动时恢复已保存的策略并重建事件监听。
    static func restore() {
        _ = ScrollEngine.shared.apply(current)
    }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: key)
        _ = ScrollEngine.shared.apply(ScrollPolicy())
    }
}
