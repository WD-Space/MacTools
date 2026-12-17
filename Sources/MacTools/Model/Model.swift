import Foundation

// MARK: - 本地化

enum L10n {
    /// 非隔离：CLI / self-test / CGEventTap 回调之外的纯逻辑层也能安全调用。
    static var isChinese: Bool {
        Locale.preferredLanguages.first?.hasPrefix("zh") ?? false
    }
    static func t(_ zh: String, _ en: String) -> String { isChinese ? zh : en }
}

struct ToolError: Error, LocalizedError, Sendable {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// 所有工具共用的轻量结果类型。
struct ToolResult: Sendable {
    var ok: Bool
    var summary: String
    var outputs: [String] = []
    var log: String = ""

    static func success(_ summary: String, outputs: [String] = [], log: String = "") -> ToolResult {
        ToolResult(ok: true, summary: summary, outputs: outputs, log: log)
    }
    static func failure(_ message: String) -> ToolResult {
        ToolResult(ok: false, summary: message, log: message)
    }
}

// MARK: - 文件模板

struct FileTemplate: Sendable, Identifiable, CaseIterable {
    let id: String
    let label: String
    let ext: String
    let icon: String
    let content: String

    var name: String { "\(id).\(ext)" }

    static let all: [FileTemplate] = [
        FileTemplate(id: "txt", label: "TXT", ext: "txt", icon: "doc.text", content: ""),
        FileTemplate(id: "md", label: "Markdown", ext: "md", icon: "doc.richtext", content: "# Title\n\n"),
        FileTemplate(id: "json", label: "JSON", ext: "json", icon: "curlybraces", content: "{}\n"),
        FileTemplate(id: "py", label: "Python", ext: "py",
                     icon: "chevron.left.forwardslash.chevron.right", content: "#!/usr/bin/env python3\n\n"),
        FileTemplate(id: "sh", label: "Shell", ext: "sh", icon: "terminal", content: "#!/bin/sh\n\n"),
        FileTemplate(id: "plist", label: "Plist", ext: "plist", icon: "list.bullet",
                     content: "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<plist version=\"1.0\"><dict></dict></plist>\n")
    ]

    static var allCases: [FileTemplate] { all }

    static func find(_ id: String) -> FileTemplate? {
        all.first { $0.id == id }
    }
}

// MARK: - 滚动策略

struct ScrollPolicy: Codable, Sendable, Equatable {
    var enabled: Bool = false
    var invertVertical: Bool = true
    /// 全局默认滚动速率倍率（0.25~3，默认 1）。未被单独设置的 App 走它。
    var defaultSpeed: Double = 1.0
    /// 按 App 覆盖速率：bundle id -> 倍率（0.25~3）。
    /// 微信等自绘列表把像素位移当成大跳跃，调低可恢复逐条流动感。
    var appSpeedRates: [String: Double] = [:]
    var smoothEnabled: Bool = true

    static var defaults: ScrollPolicy { ScrollPolicy() }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        invertVertical = try c.decodeIfPresent(Bool.self, forKey: .invertVertical) ?? true
        defaultSpeed = try c.decodeIfPresent(Double.self, forKey: .defaultSpeed) ?? 1.0
        appSpeedRates = try c.decodeIfPresent([String: Double].self, forKey: .appSpeedRates) ?? [:]
        smoothEnabled = try c.decodeIfPresent(Bool.self, forKey: .smoothEnabled) ?? true
    }
}

// MARK: - 子进程

struct ProcessSpec: Sendable {
    var executablePath: String
    var arguments: [String] = []
    var environment: [String: String] = [:]
    var workingDirectory: String?
    var stdinData: Data?
    var timeoutSec: TimeInterval = 120
}

struct ProcessOutput: Sendable {
    var exitCode: Int32
    var stdout: String
    var stderr: String
    var ok: Bool { exitCode == 0 }
}
