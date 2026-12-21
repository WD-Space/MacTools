import Foundation

/// 三个内置工具 —— 就是 App 本身的能力。
enum ToolID: String, CaseIterable, Identifiable, Sendable {
    case scroll
    case archive
    case newfile

    var id: String { rawValue }

    var zhName: String {
        switch self {
        case .scroll: return "鼠标滚动"
        case .archive: return "解压"
        case .newfile: return "新建文件"
        }
    }

    var enName: String {
        switch self {
        case .scroll: return "Mouse Scroll"
        case .archive: return "Unarchive"
        case .newfile: return "New File"
        }
    }

    var name: String { L10n.t(zhName, enName) }

    var zhSummary: String {
        switch self {
        case .scroll: return "滚轮方向改成 Windows 习惯，逐帧平滑，按 App 排除。"
        case .archive: return "zip / tar / gz 直接解，rar / 7z 复用本机工具。"
        case .newfile: return "访达右键新建 txt / md / json / py / sh，重名自动加序号。"
        }
    }

    var enSummary: String {
        switch self {
        case .scroll: return "Windows-style wheel direction, frame-smoothed, with per-app exclusions."
        case .archive: return "Unzip zip / tar / gz directly; reuse local tools for rar / 7z."
        case .newfile: return "Right-click in Finder to create txt / md / json / py / sh; duplicates renumber."
        }
    }

    var summary: String { L10n.t(zhSummary, enSummary) }

    var icon: String {
        switch self {
        case .scroll: return "waveform"
        case .archive: return "doc.zipper"
        case .newfile: return "doc.badge.plus"
        }
    }
}
