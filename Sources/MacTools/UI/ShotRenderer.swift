import Foundation
import SwiftUI
import AppKit

/// 截图降级通道：在**已运行的 GUI 进程内**用 ImageRenderer 离屏渲染主界面。
/// 不依赖「屏幕录制」TCC，也不用 System Events（避开「自动化」TCC）。
/// 主路径仍是 screencapture；只有拿不到授权时才走这里。
@MainActor
enum ShotRenderer {

    static func selection(for scene: String) -> SidebarItem? {
        switch scene {
        case "main", "tools": return .initial
        case "scroll": return .tool(.scroll)
        case "archive": return .tool(.archive)
        case "newfile": return .tool(.newfile)
        case "settings", "permissions": return .settings
        case "about": return .about
        default: return nil
        }
    }

    static func render(scene: String, to path: String) throws {
        if let item = selection(for: scene) { AppState.shared.selection = item }
        let content = MainView()
            .environmentObject(AppState.shared)
            .frame(width: 1280, height: 800)
            .background(Color(NSColor.windowBackgroundColor))
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            throw ToolError("离屏渲染失败：ImageRenderer 未产出图像")
        }
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try png.write(to: url, options: .atomic)
    }
}
