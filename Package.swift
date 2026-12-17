// swift-tools-version: 5.9
import PackageDescription

/// 零外部依赖是刻意的设计：只链接系统框架（SwiftUI / AppKit / CoreGraphics /
/// CoreVideo / PDFKit / ApplicationServices），不捆绑、不下载任何第三方二进制。
/// 这样 .app 本体始终保持在几 MB 量级。
let package = Package(
    name: "MacTools",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "mactools", targets: ["MacTools"])
    ],
    targets: [
        // tools-version 5.9 天然使用 Swift 5 语言模式，无需显式 unsafeFlags。
        .executableTarget(name: "MacTools", path: "Sources/MacTools")
    ]
)
