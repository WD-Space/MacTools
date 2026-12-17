import Foundation

/// 解压 / 列出压缩包。只用绝对路径的系统命令，参数走数组，不经 shell。
/// zip / tar 系列零依赖；rar / 7z 复用用户本机已安装的开源 CLI，找不到时给明确提示。
enum ArchiveTool {
    static let acceptedExtensions = ["zip", "tar", "gz", "tgz", "bz2", "xz", "rar", "7z"]

    static func list(input: String) async throws -> ToolResult {
        try validate(input: input)
        let ext = (input as NSString).pathExtension.lowercased()
        let (bin, argv) = try command(ext: ext, input: input, output: nil, list: true)
        let out = try await ProcessRunner.run(ProcessSpec(executablePath: bin,
                                                          arguments: argv,
                                                          timeoutSec: 300))
        guard out.ok else {
            return .failure(L10n.t("读取失败：\(out.stderr.trimmingCharacters(in: .whitespacesAndNewlines))",
                                   "Failed: \(out.stderr.trimmingCharacters(in: .whitespacesAndNewlines))"))
        }
        return .success(L10n.t("已列出压缩包内容", "Archive contents listed"),
                        log: out.stdout.isEmpty ? out.stderr : out.stdout)
    }

    static func extract(input: String, output: String?) async throws -> ToolResult {
        try validate(input: input)
        let ext = (input as NSString).pathExtension.lowercased()
        let destination = output?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved: String
        if let destination, !destination.isEmpty {
            resolved = destination
        } else {
            resolved = (input as NSString).deletingLastPathComponent
        }
        try FileManager.default.createDirectory(atPath: resolved, withIntermediateDirectories: true)

        let (bin, argv) = try command(ext: ext, input: input, output: resolved, list: false)
        let out = try await ProcessRunner.run(ProcessSpec(executablePath: bin,
                                                          arguments: argv,
                                                          timeoutSec: 300))
        guard out.ok else {
            return .failure(L10n.t("解压失败：\(out.stderr.trimmingCharacters(in: .whitespacesAndNewlines))",
                                   "Extraction failed: \(out.stderr.trimmingCharacters(in: .whitespacesAndNewlines))"))
        }
        return .success(L10n.t("已解压到 \(resolved)", "Extracted to \(resolved)"),
                        outputs: [resolved],
                        log: out.stdout.isEmpty ? out.stderr : out.stdout)
    }

    private static func validate(input: String) throws {
        guard !input.isEmpty else { throw ToolError(L10n.t("请先拖入压缩包", "Drop an archive first")) }
        guard FileManager.default.fileExists(atPath: input) else {
            throw ToolError(L10n.t("文件不存在：\(input)", "File not found: \(input)"))
        }
        let ext = (input as NSString).pathExtension.lowercased()
        guard acceptedExtensions.contains(ext) else {
            throw ToolError(L10n.t("不支持的格式 .\(ext)", "Unsupported format .\(ext)"))
        }
    }

    /// 返回 (绝对路径, 参数数组)。每个 bin 都写死或来自本机固定目录。
    private static func command(ext: String, input: String, output: String?,
                                list: Bool) throws -> (String, [String]) {
        switch ext {
        case "zip":
            return list
                ? (SystemBinaries.unzip, ["-l", input])
                : (SystemBinaries.unzip, ["-o", input, "-d", output!])
        case "tar", "tgz", "gz", "bz2", "xz":
            return list
                ? (SystemBinaries.tar, ["-tf", input])
                : (SystemBinaries.tar, ["-xf", input, "-C", output!])
        case "rar":
            guard let bin = localBinary(["unar", "lsar", "unrar"]) else {
                throw ToolError(L10n.t("解压 rar 需要本机安装 unar（brew install unar）。",
                                       "Extracting rar needs unar installed locally (brew install unar)."))
            }
            if bin.hasSuffix("/unar") {
                return list
                    ? (localBinary(["lsar"]) ?? bin, ["-l", input])
                    : (bin, ["-f", "-o", "-d", output!, input])
            }
            return list ? (bin, ["l", input]) : (bin, ["x", "-y", input, output!])
        case "7z":
            guard let bin = localBinary(["7zz", "7z"]) else {
                throw ToolError(L10n.t("解压 7z 需要本机安装 7zz（brew install sevenzip）。",
                                       "Extracting 7z needs 7zz installed locally (brew install sevenzip)."))
            }
            return list
                ? (bin, ["l", input])
                : (bin, ["x", "-y", "-o" + output!, input])
        default:
            throw ToolError(L10n.t("不支持的格式 .\(ext)", "Unsupported format .\(ext)"))
        }
    }

    static func hasLocalBinary(_ names: [String]) -> Bool {
        localBinary(names) != nil
    }

    private static func localBinary(_ names: [String]) -> String? {
        for dir in ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"] {
            for name in names {
                let path = "\(dir)/\(name)"
                if FileManager.default.isExecutableFile(atPath: path) { return path }
            }
        }
        return nil
    }
}
