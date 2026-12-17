import Foundation

/// 系统命令后端的**绝对路径白名单**。
///
/// 为什么不用裸命令名：本机 PATH 可能被其它 App 注入的 shim 目录污染
/// （实测 `tar` / `zip` / `7zz` 会被解析到第三方 brokered-bin 目录，且 `7zz`
/// 甚至是一个 shell 脚本文本）。`Process.executableURL` 本身也不查 PATH。
/// 所以调用的命令必须命中这张表，且是写死的绝对路径。
enum SystemBinaries {
    static let ditto = "/usr/bin/ditto"
    static let tar = "/usr/bin/tar"
    static let unzip = "/usr/bin/unzip"
    static let zip = "/usr/bin/zip"
    static let sips = "/usr/bin/sips"
    static let textutil = "/usr/bin/textutil"
    static let hdiutil = "/usr/bin/hdiutil"
    static let file = "/usr/bin/file"
    static let shasum = "/usr/bin/shasum"

    static let all: [String] = [
        ditto, tar, unzip, zip, sips, textutil, hdiutil, file, shasum
    ]
    static let allowed = Set(all)

    static func isAllowed(_ path: String) -> Bool { allowed.contains(path) }

    static func describe() -> String {
        all.map { path -> String in
            let exists = FileManager.default.isExecutableFile(atPath: path)
            return "  \(exists ? "✓" : "✗") \(path)"
        }.joined(separator: "\n")
    }
}
