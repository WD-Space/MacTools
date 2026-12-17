import Foundation
import AppKit

/// 读取访达当前窗口目录。NSAppleScript 必须在主线程跑。
@MainActor
enum FinderPath {
    static func frontWindowPath() -> Result<String, ToolError> {
        let source = """
        tell application "Finder"
            if (count of windows) is 0 then return ""
            try
                return POSIX path of (target of front window as alias)
            on error
                return ""
            end try
        end tell
        """
        var errorInfo: NSDictionary?
        let script = NSAppleScript(source: source)
        let result = script?.executeAndReturnError(&errorInfo)
        if let desc = errorInfo?["NSAppleScriptErrorMessage"] as? String {
            return .failure(ToolError(L10n.t("读取访达路径失败，请在「系统设置 → 隐私与安全性 → 自动化」中允许 MacTools 控制访达。(\(desc))",
                                            "Cannot read Finder path. Allow MacTools to control Finder in System Settings → Privacy → Automation. (\(desc))")))
        }
        guard let path = result?.stringValue, !path.isEmpty else {
            return .failure(ToolError(L10n.t("没有打开的访达窗口，已改为桌面。", "No Finder window open; using Desktop instead.")))
        }
        return .success(path)
    }
}

/// 新建文件。模板、命名、路径校验全部内置。
enum NewFileTool {
    static var defaultName: String { L10n.t("未命名", "Untitled") }

    static var desktopURL: URL {
        NSSearchPathForDirectoriesInDomains(.desktopDirectory, .userDomainMask, true).first
            .map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Desktop", isDirectory: true)
    }

    static func create(templateID: String, filename: String, directory: URL?) async throws -> ToolResult {
        guard let template = FileTemplate.find(templateID) else {
            throw ToolError(L10n.t("未知模板：\(templateID)", "Unknown template: \(templateID)"))
        }
        let rawName = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawName.isEmpty else { throw ToolError(L10n.t("请输入文件名", "Enter a file name")) }

        let name: String
        if (rawName as NSString).pathExtension.lowercased() == template.ext.lowercased() {
            name = rawName
        } else {
            name = "\(rawName).\(template.ext)"
        }

        let url = try uniqueURL(directory: directory ?? desktopURL, filename: name)
        try template.content.write(to: url, atomically: true, encoding: .utf8)
        return .success(L10n.t("已创建 \(url.lastPathComponent)", "Created \(url.lastPathComponent)"),
                        outputs: [url.path])
    }

    /// 文件名来自面板 / 命令行 / 访达扩展，一律当作不可信输入。
    private static func uniqueURL(directory: URL, filename: String) throws -> URL {
        guard !filename.isEmpty,
              filename.utf8.count <= 255,
              !filename.contains("/"), !filename.contains("\\"),
              filename.rangeOfCharacter(from: .controlCharacters) == nil,
              !filename.split(separator: ".", omittingEmptySubsequences: false)
                        .contains(where: { $0 == ".." }),
              (filename as NSString).lastPathComponent == filename else {
            throw ToolError(L10n.t("文件名非法：不能包含路径分隔符、控制字符或 ..",
                                   "Invalid name: no path separators, control characters or .."))
        }
        let fm = FileManager.default
        let root = directory.standardizedFileURL
        let base = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension
        var candidate = root.appendingPathComponent(filename)
        var n = 2
        while fm.fileExists(atPath: candidate.path) {
            candidate = root.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
            n += 1
            if n > 999 { throw ToolError(L10n.t("同名文件过多，请换一个文件名", "Too many duplicates; choose another name")) }
        }
        return candidate
    }

    /// 访达扩展传来的目录：必须存在、可写、非符号链接，且不落在系统关键路径。
    static func validatedDirectory(_ raw: String) throws -> URL {
        guard raw.hasPrefix("/"), !raw.contains("\0"),
              !raw.split(separator: "/").contains(where: { $0 == ".." }) else {
            throw ToolError(L10n.t("目标目录必须是合法绝对路径", "Target must be a valid absolute path"))
        }
        let url = URL(fileURLWithPath: raw, isDirectory: true).standardizedFileURL
        let path = url.path
        for prefix in ["/", "/System", "/usr", "/bin", "/sbin", "/Library", "/Applications"] {
            if path == prefix || path.hasPrefix(prefix + "/") {
                throw ToolError(L10n.t("不允许写入系统目录：\(prefix)", "Writing to system folders is not allowed: \(prefix)"))
            }
        }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else {
            throw ToolError(L10n.t("目标目录不存在或不是文件夹：\(path)", "Target is missing or not a folder: \(path)"))
        }
        guard FileManager.default.isWritableFile(atPath: path) else {
            throw ToolError(L10n.t("目标目录不可写：\(path)", "Target folder is not writable: \(path)"))
        }
        if let attrs = try? FileManager.default.attributesOfItem(atPath: path),
           let type = attrs[.type] as? FileAttributeType, type == .typeSymbolicLink {
            throw ToolError(L10n.t("不接受符号链接目录", "Symlinked folders are not accepted"))
        }
        return url
    }
}
