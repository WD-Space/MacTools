import Foundation

/// App 级偏好，与任何具体工具无关。
enum AppPreferences {
    private static let hideStatusIconKey = "MacTools.HideStatusIcon"

    static var hideStatusIcon: Bool {
        get { UserDefaults.standard.bool(forKey: hideStatusIconKey) }
        set { UserDefaults.standard.set(newValue, forKey: hideStatusIconKey) }
    }
}
