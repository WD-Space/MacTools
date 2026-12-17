import Foundation

/// 解压所用系统命令的绝对路径。
///
/// 为什么不用裸命令名：本机 PATH 可能被其它 App 注入的 shim 目录污染，
/// 而 `Process.executableURL` 本身也不查 PATH。所以写死绝对路径。
enum SystemBinaries {
    static let tar = "/usr/bin/tar"
    static let unzip = "/usr/bin/unzip"

    static let all: [String] = [tar, unzip]

    static func describe() -> String {
        all.map { path -> String in
            let exists = FileManager.default.isExecutableFile(atPath: path)
            return "  \(exists ? "✓" : "✗") \(path)"
        }.joined(separator: "\n")
    }
}
