import Foundation

/// App 级偏好，与任何具体工具无关。
enum AppPreferences {
    private static let hideStatusIconKey = "MacTools.HideStatusIcon"
    private static let hideDockIconKey = "MacTools.HideDockIcon"

    static var hideStatusIcon: Bool {
        get { UserDefaults.standard.bool(forKey: hideStatusIconKey) }
        set { UserDefaults.standard.set(newValue, forKey: hideStatusIconKey) }
    }

    static var hideDockIcon: Bool {
        get { UserDefaults.standard.bool(forKey: hideDockIconKey) }
        set { UserDefaults.standard.set(newValue, forKey: hideDockIconKey) }
    }
}
