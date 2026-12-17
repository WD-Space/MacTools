import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - 设计系统

enum Theme {
    static let accent = Color.accentColor
    static let accentGradient = LinearGradient(
        colors: [Color.accentColor, Color.accentColor.opacity(0.55)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    static let canvas = Color(nsColor: .windowBackgroundColor)
    static let card = Color(nsColor: .controlBackgroundColor)
    static let cardRaised = Color(nsColor: .controlBackgroundColor).opacity(0.92)
    static let subtle = Color(nsColor: .tertiaryLabelColor)
    static let secondary = Color(nsColor: .secondaryLabelColor)
    static let separator = Color(nsColor: .separatorColor)

    static func toolColor(_ tool: ToolID) -> Color {
        switch tool {
        case .archive: return .orange
        case .scroll: return .blue
        case .newfile: return .green
        }
    }
}

/// 彩色圆角图标底座，用于工具卡片和标题。
struct AccentIcon: View {
    let systemImage: String
    let color: Color
    var size: CGFloat = 42
    var filled: Bool = false

    var body: some View {
        ZStack {
            if filled {
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .fill(LinearGradient(colors: [color, color.opacity(0.72)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            } else {
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .fill(LinearGradient(colors: [color.opacity(0.26), color.opacity(0.08)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            Image(systemName: systemImage)
                .font(.system(size: size * 0.46, weight: .semibold))
                .foregroundStyle(filled ? .white : color)
        }
        .frame(width: size, height: size)
        .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .stroke(filled ? .white.opacity(0.25) : color.opacity(0.20), lineWidth: 1))
        .shadow(color: color.opacity(filled ? 0.28 : 0.10), radius: filled ? 8 : 3, y: 2)
    }
}

/// 统一的卡片容器：圆角、柔和阴影、细描边、可选强调色。
struct Card<Content: View>: View {
    let content: Content
    var accent: Color?
    var padding: CGFloat = 18

    init(@ViewBuilder _ content: () -> Content) {
        self.content = content(); self.accent = nil; self.padding = 18
    }
    init(accent: Color, @ViewBuilder _ content: () -> Content) {
        self.content = content(); self.accent = accent; self.padding = 18
    }
    init(accent: Color, padding: CGFloat, @ViewBuilder _ content: () -> Content) {
        self.content = content(); self.accent = accent; self.padding = padding
    }

    var body: some View {
        content
            .padding(padding)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.card)
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [.white.opacity(0.06), .clear],
                                             startPoint: .top, endPoint: .bottom))
                }
                .shadow(color: .black.opacity(0.07), radius: 12, y: 4)
            )
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(accent?.opacity(0.32) ?? Theme.separator.opacity(0.5),
                        lineWidth: accent == nil ? 1 : 1.5))
    }
}

/// 工具页统一的标题头：图标 + 名称 + 简介 + 可选状态徽标。
struct ToolHeader: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    var status: String?
    var statusColor: Color = .green

    var body: some View {
        HStack(spacing: 14) {
            AccentIcon(systemImage: icon, color: color, size: 54, filled: true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Text(title)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                    if let status {
                        StatusPill(text: status, color: statusColor)
                    }
                }
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }
}

struct SectionTitle: View {
    let title: String
    let subtitle: String?
    var systemImage: String?
    var iconColor: Color?

    init(_ title: String, _ subtitle: String? = nil, systemImage: String? = nil, iconColor: Color? = nil) {
        self.title = title; self.subtitle = subtitle; self.systemImage = systemImage; self.iconColor = iconColor
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(iconColor ?? Theme.accent)
                    .frame(width: 24)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(Theme.subtle)
                }
            }
        }
    }
}

struct StatusPill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(color.opacity(0.13)))
            .overlay(Capsule().stroke(color.opacity(0.28), lineWidth: 1))
            .foregroundStyle(color)
    }
}

/// 格式支持标签：绿色=可用，灰色=需要本机安装工具。
struct FormatTag: View {
    let text: String
    let ready: Bool

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(ready ? .green : .orange).frame(width: 6, height: 6)
            Text(text).font(.caption.weight(.medium))
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Capsule().fill(ready ? Color.green.opacity(0.10) : Color.orange.opacity(0.10)))
        .overlay(Capsule().stroke(ready ? Color.green.opacity(0.25) : Color.orange.opacity(0.25), lineWidth: 1))
        .foregroundStyle(ready ? .green : .orange)
    }
}

struct LogView: View {
    let text: String

    var body: some View {
        ScrollView {
            Text(text.isEmpty ? L10n.t("暂无输出", "No output yet") : text)
                .font(.system(.caption, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(12)
        }
        .frame(height: 120)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .textBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.separator.opacity(0.5)))
    }
}

/// 拖拽文件入口。
struct FileDropZone: View {
    @Binding var path: String
    var placeholder: String = "拖入文件，或点击选择"
    var allowedExtensions: [String]? = nil
    @State private var targeted = false

    var body: some View {
        HStack(spacing: 14) {
            AccentIcon(systemImage: path.isEmpty ? "square.and.arrow.down" : "doc.fill",
                       color: Theme.accent, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(path.isEmpty ? placeholder : (path as NSString).lastPathComponent)
                    .font(.callout.weight(.medium))
                    .lineLimit(1).truncationMode(.middle)
                if !path.isEmpty {
                    Text(path).font(.caption2).foregroundStyle(Theme.subtle)
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer()
            Button(L10n.t("选择…", "Choose…")) { pick() }.controlSize(.small)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14)
            .fill(targeted ? Theme.accent.opacity(0.12) : Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .stroke(targeted ? Theme.accent : Theme.separator,
                    style: StrokeStyle(lineWidth: targeted ? 2 : 1.2, dash: [6, 4])))
        .scaleEffect(targeted ? 1.01 : 1)
        .animation(.easeOut(duration: 0.15), value: targeted)
        .contentShape(Rectangle())
        .onTapGesture { pick() }
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            guard let p = providers.first else { return false }
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                if let url { Task { @MainActor in path = url.path } }
            }
            return true
        }
    }

    private func pick() {
        if let chosen = FilePickers.pickFile(allowedExtensions: allowedExtensions) { path = chosen }
    }
}

@MainActor
enum FilePickers {
    static func pickFile(allowedExtensions: [String]? = nil) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if let exts = allowedExtensions {
            panel.allowedContentTypes = exts.compactMap { UTType(filenameExtension: $0) }
        }
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    static func pickFolder() -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}
