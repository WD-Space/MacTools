import Foundation

/// 主 App 与 Finder 扩展共享的偏好。
///
/// 扩展沙箱化，通过 entitlements 的 `shared-preference.read-only` 只读主 App
/// （bundle id `com.mactools.app`）的标准偏好域，因此两边都用 UserDefaults.standard。
enum SharedPreferences {
    private static let enabledTemplatesKey = "MacTools.EnabledTemplates"

    /// 右键菜单里要显示的模板 ID；nil 表示尚未设置（显示全部）。
    static var enabledTemplateIDs: [String]? {
        get { UserDefaults.standard.stringArray(forKey: enabledTemplatesKey) }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue, forKey: enabledTemplatesKey)
            } else {
                UserDefaults.standard.removeObject(forKey: enabledTemplatesKey)
            }
        }
    }

    static func isTemplateEnabled(_ id: String) -> Bool {
        guard let enabled = enabledTemplateIDs else { return true }
        return enabled.contains(id)
    }
}
