import Foundation
import SwiftUI

/// 侧栏选中的页面。工具全部直接内置。
enum SidebarItem: Hashable {
    case tool(ToolID)
    case companions
    case settings
    case about

    static var initial: SidebarItem { .tool(.scroll) }
}

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var selection: SidebarItem? = .initial
    @Published var errorMessage: String?
    @Published var permissionTick = 0

    private init() {}
}
