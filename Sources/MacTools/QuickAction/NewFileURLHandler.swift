import Foundation
import AppKit

/// 处理 Finder Sync 扩展发来的 `mactool://newfile?dir=…&template=…`。
///
/// 扩展运行在沙箱里，不直接写文件；宿主未沙箱化，用内置模板与重名递增
/// 逻辑落盘。目录始终经过 `validatedDirectory` 白名单校验，
/// 非法或不可写时降级到桌面，绝不写系统目录。
@MainActor
enum NewFileURLHandler {

    static func handle(_ url: URL) async {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first(where: { $0.name == name })?.value
        }

        let rawDirectory = value("dir")
        let requested = value("template") ?? "txt"
        let templateID = FileTemplate.find(requested) != nil ? requested : "txt"

        if value("choose") == "1" {
            NewFilePanelLauncher.launch(directory: rawDirectory)
            return
        }

        let directory = rawDirectory.flatMap { try? NewFileTool.validatedDirectory($0) }
        await create(templateID: templateID, directory: directory)
    }

    private static func create(templateID: String, directory: URL?) async {
        do {
            let result = try await NewFileTool.create(
                templateID: templateID,
                filename: NewFileTool.defaultName,
                directory: directory)
            print("[MacTools] \(result.summary)")

            NSApp.requestUserAttention(.informationalRequest)
            if let path = result.outputs.first,
               FileManager.default.fileExists(atPath: path) {
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.activates = true
                NSWorkspace.shared.open(URL(fileURLWithPath: path),
                                        configuration: configuration,
                                        completionHandler: nil)
            }
        } catch {
            print("[MacTools] new file failed: \(error.localizedDescription)")
        }
    }
}

/// Finder 扩展的注册、启用与状态诊断。
enum FinderExtensionSupport {
    static let extensionID = "com.mactools.app.MacToolsFinder"

    private static let pluginkit = "/usr/bin/pluginkit"
    private static let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    private static func run(_ path: String, _ args: [String]) -> String {
        guard FileManager.default.isExecutableFile(atPath: path) else { return "" }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = args
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        do { try task.run() } catch { return error.localizedDescription }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }

    private static var extensionURL: URL? {
        Bundle.main.builtInPlugInsURL?
            .appendingPathComponent("MacToolsFinder.appex", isDirectory: true)
    }

    /// 原始状态行：`+` 开头=已启用，`-` 开头=已安装未启用，空=未注册。
    static func status() -> String {
        let output = run(pluginkit, ["-m", "-A", "-D", "-vv", "-i", extensionID])
        return output.split(separator: "\n")
            .first(where: { $0.contains(extensionID) && $0.contains("(") })
            .map(String.init) ?? ""
    }

    static func isEnabled() -> Bool {
        status().trimmingCharacters(in: .whitespaces).hasPrefix("+")
    }

    /// 注册并启用扩展。重打包后必须重跑：旧路径注册会失效。
    static func install() -> String {
        guard let appex = extensionURL else {
            return L10n.t("找不到内置扩展包", "Bundled extension not found")
        }
        guard FileManager.default.fileExists(atPath: appex.path) else {
            return L10n.t("扩展文件不存在：\(appex.path)", "Extension missing: \(appex.path)")
        }
        // 旧注册先清掉，避免指向上一版签名。
        _ = run(pluginkit, ["-r", appex.path])
        if FileManager.default.isExecutableFile(atPath: lsregister),
           let app = Bundle.main.bundleURL as URL? {
            _ = run(lsregister, ["-f", app.path])
        }
        _ = run(pluginkit, ["-a", appex.path])

        // 等系统确认注册完成，再尝试直接启用，省掉用户手动勾选。
        for _ in 0..<12 {
            let line = status()
            if !line.isEmpty {
                _ = run(pluginkit, ["-e", "use", "-i", extensionID])
                restartFinder()
                return L10n.t("已注册并启用扩展，访达正在重启。", "Extension registered and enabled; restarting Finder.")
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return L10n.t("已提交注册但系统尚未确认，请到系统设置里勾选 MacToolsFinder 并重启访达。",
                      "Registration submitted but not confirmed. Enable MacToolsFinder in System Settings and restart Finder.")
    }

    static func restartFinder() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        task.arguments = ["Finder"]
        try? task.run()
        task.waitUntilExit()
    }

    static func openExtensionsSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.ExtensionsPreferences",
            "x-apple.systempreferences:com.apple.LoginItems-Settings.extension",
            "x-apple.systempreferences:com.apple.General-Settings.extension?LoginItems"
        ]
        for raw in candidates {
            guard let url = URL(string: raw) else { continue }
            if NSWorkspace.shared.open(url) { return }
        }
    }
}
