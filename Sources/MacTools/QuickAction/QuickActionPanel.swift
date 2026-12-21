import Foundation
import AppKit
import SwiftUI

/// 右键快速操作唤起的「新建文件」面板。
///
/// 刻意用独立 NSPanel + SwiftUI 托管：panel mode 下 App 的 Scene 是空的，不加载
/// 主窗口；不经过 mactool://（会激活主窗口且需要编码目录）；不进入 CLIRunner
/// （信号量阻塞主线程会死锁）。模板与默认名来自内置模板表。
private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
enum QuickActionPanel {

    fileprivate struct Choice: Identifiable {
        let id: String
        let label: String
        let ext: String

        var icon: String {
            switch id {
            case "txt": return "doc.text"
            case "md": return "doc.richtext"
            case "json": return "curlybraces"
            case "py": return "chevron.left.forwardslash.chevron.right"
            case "sh": return "terminal"
            default: return "doc"
            }
        }
    }

    static func presentAndTerminate(args: [String]) async {
        // panel mode 下 SwiftUI 仍可能建一个空窗口；弹面板前全部收起。
        for window in NSApp.windows { window.orderOut(nil) }

        let choices = loadChoices()
        guard !choices.isEmpty else {
            print("✗ 找不到内置「新建文件」模板")
            NSApp.terminate(nil)
            return
        }

        let rawDir = option("--dir", in: args)
        let directory = rawDir.flatMap { try? NewFileTool.validatedDirectory($0) }
        let savedID = UserDefaults.standard.string(forKey: "MacTools.QuickActionTemplate") ?? "txt"
        let defaultID = choices.contains(where: { $0.id == savedID }) ? savedID : choices[0].id

        let model = PanelModel(templateID: defaultID, filename: loadFilenameDefault())
        let view = NewFilePanelView(model: model, choices: choices, directory: directory)
        let panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 520, height: 440),
                            styleMask: [.titled, .closable],
                            backing: .buffered, defer: false)
        panel.title = L10n.t("新建文件", "New File")
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.contentView = NSHostingView(rootView: view)

        model.onCreate = { NSApp.stopModal(withCode: .alertFirstButtonReturn) }
        model.onCancel = { NSApp.stopModal(withCode: .alertSecondButtonReturn) }

        // 保持 .accessory，避免面板短暂在程序坞出现图标；KeyPanel 可以成为 key window。
        NSApp.activate(ignoringOtherApps: true)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()

        // 面板若因策略没拿到键盘焦点，也不能永久占着一个进程。
        let timeout = DispatchWorkItem {
            guard NSApp.modalWindow === panel else { return }
            NSApp.stopModal(withCode: .alertSecondButtonReturn)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 45, execute: timeout)
        let escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53 else { return event } // Escape
            NSApp.stopModal(withCode: .alertSecondButtonReturn)
            return nil
        }

        let response = NSApp.runModal(for: panel)
        timeout.cancel()
        if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
        panel.orderOut(nil)

        guard response == .alertFirstButtonReturn else {
            NSApp.terminate(nil)
            return
        }
        let chosenID = model.templateID
        guard choices.contains(where: { $0.id == chosenID }) else {
            NSApp.terminate(nil)
            return
        }

        do {
            let result = try await NewFileTool.create(
                templateID: chosenID,
                filename: model.filename,
                directory: directory)
            UserDefaults.standard.set(chosenID, forKey: "MacTools.QuickActionTemplate")
            print(result.summary)
            if !result.log.isEmpty { print(result.log) }
        } catch {
            print("✗ \(error.localizedDescription)")
        }
        NSApp.terminate(nil)
    }

    private static func loadChoices() -> [Choice] {
        FileTemplate.all.map { Choice(id: $0.id, label: $0.label, ext: $0.ext) }
    }

    private static func loadFilenameDefault() -> String {
        NewFileTool.defaultName
    }

    private static func option(_ name: String, in args: [String]) -> String? {
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
}

// MARK: - 面板状态

@MainActor
final class PanelModel: ObservableObject {
    @Published var templateID: String
    @Published var filename: String
    var onCreate: () -> Void = {}
    var onCancel: () -> Void = {}

    init(templateID: String, filename: String) {
        self.templateID = templateID
        self.filename = filename
    }
}

// MARK: - 面板视图

@MainActor
private struct NewFilePanelView: View {
    @ObservedObject var model: PanelModel
    let choices: [QuickActionPanel.Choice]
    let directory: URL?
    @FocusState private var nameFocused: Bool

    private var selected: QuickActionPanel.Choice? {
        choices.first(where: { $0.id == model.templateID })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                AccentIcon(systemImage: "doc.badge.plus", color: .green, size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("新建文件", "New File"))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    Text(directory.map { L10n.t("创建到：\($0.path)", "Create in: \($0.path)") }
                         ?? L10n.t("未能确定当前目录，将创建到桌面。",
                                   "Could not determine the folder; the file will be created on the Desktop."))
                        .font(.caption).foregroundStyle(Theme.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer()
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("选择模板", "Choose a template"))
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                    ForEach(choices) { choice in
                        templateTile(choice)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("文件名", "Name"))
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
                HStack(spacing: 6) {
                    TextField("", text: $model.filename)
                        .textFieldStyle(.roundedBorder)
                        .focused($nameFocused)
                    if let selected {
                        Text(".\(selected.ext)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(Theme.secondary)
                    }
                }
                Text(L10n.t("留空或同名时会自动使用「未命名」并加序号。",
                            "Blank or duplicate names become Untitled with a numeric suffix."))
                    .font(.caption2).foregroundStyle(Theme.subtle)
            }

            Spacer(minLength: 0)

            HStack {
                Button(L10n.t("取消", "Cancel")) { model.onCancel() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(L10n.t("创建", "Create")) { model.onCreate() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.filename.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520, height: 440)
        .background(Theme.canvas)
        .onAppear { nameFocused = true }
    }

    @ViewBuilder
    private func templateTile(_ choice: QuickActionPanel.Choice) -> some View {
        let active = choice.id == model.templateID
        Button {
            model.templateID = choice.id
        } label: {
            VStack(spacing: 7) {
                Image(systemName: choice.icon)
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(active ? Theme.accent : Theme.secondary)
                Text(choice.label)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Text(".\(choice.ext)")
                    .font(.caption2)
                    .foregroundStyle(Theme.subtle)
            }
            .frame(maxWidth: .infinity, minHeight: 78)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(active ? Theme.accent.opacity(0.12) : Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(active ? Theme.accent : Theme.separator.opacity(0.7),
                        lineWidth: active ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }
}
