import Foundation
import SwiftUI
import AppKit
import Carbon.HIToolbox

@main
struct MacToolsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        let args = Array(CommandLine.arguments.dropFirst())
        if let first = args.first, first.hasPrefix("--") {
            if QuickActionLaunch.shouldEnterPanelMode(args) {
                QuickActionLaunch.enter(args)
                return
            }
            exit(CLIRunner.run(args))
        }
    }

    var body: some Scene {
        WindowGroup {
            if QuickActionLaunch.isPanelMode {
                EmptyView()
            } else {
                MainView().environmentObject(AppState.shared)
            }
        }
        .defaultSize(width: 1040, height: 700)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

// MARK: - URL 路由

@MainActor
enum SceneRouter {
    static func handle(_ url: URL) {
        guard url.scheme?.lowercased() == "mactool",
              url.host?.lowercased() == "newfile" else { return }
        Task { @MainActor in await NewFileURLHandler.handle(url) }
    }
}

// MARK: - CLI

private final class IntBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Int32 = 1
    func set(_ v: Int32) { lock.lock(); value = v; lock.unlock() }
    var get: Int32 { lock.lock(); defer { lock.unlock() }; return value }
}

enum CLIRunner {
    static func run(_ args: [String]) -> Int32 {
        let sem = DispatchSemaphore(value: 0)
        let box = IntBox()
        Task.detached {
            box.set(await execute(args))
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 180)
        return box.get
    }

    private static func option(_ name: String, in args: [String]) -> String? {
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static func execute(_ args: [String]) async -> Int32 {
        let cmd = args.first ?? "--help"
        do {
            switch cmd {
            case "--help", "-h":
                print(Usage.text); return 0
            case "--version", "-v":
                print("MacTools \(AppVersion.display) build \(HostBuild.current)"); return 0
            case "--self-test":
                return await SelfTest.run()
            case "--backends":
                print(SystemBinaries.describe()); return 0
            case "--new-file":
                let templateID = option("--template", in: args) ?? "txt"
                let name = option("--name", in: args) ?? NewFileTool.defaultName
                let directory = try option("--dir", in: args)
                    .map { try NewFileTool.validatedDirectory($0) }
                let result = try await NewFileTool.create(templateID: templateID,
                                                          filename: name,
                                                          directory: directory)
                print(result.summary)
                return result.ok ? 0 : 1
            default:
                print("未知参数：\(cmd)\n\n\(Usage.text)"); return 1
            }
        } catch {
            print("✗ \(error.localizedDescription)"); return 1
        }
    }
}

// MARK: - AppDelegate / 菜单栏

extension Notification.Name {
    static let macToolsStatusIconVisibilityChanged =
        Notification.Name("com.mactools.statusIconVisibilityChanged")
    static let macToolsDockIconVisibilityChanged =
        Notification.Name("com.mactools.dockIconVisibilityChanged")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if QuickActionLaunch.isPanelMode {
            NSApp.setActivationPolicy(.accessory)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                Task { @MainActor in
                    await QuickActionPanel.presentAndTerminate(args: QuickActionLaunch.pendingArgs)
                }
            }
            return
        }
        setupMenuBar()
        NewFileHotKey.register()
        applyStatusIconVisibility()
        applyDockIconVisibility()
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        // SwiftUI 创建窗口后可能重置 activation policy，稍后再确认一次。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.applyDockIconVisibility()
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(statusIconVisibilityChanged(_:)),
            name: .macToolsStatusIconVisibilityChanged, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(dockIconVisibilityChanged(_:)),
            name: .macToolsDockIconVisibilityChanged, object: nil)
        ScrollEngine.shared.setFrontmostBundleId(
            NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontAppChanged(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        ScrollTool.restore()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        Task { @MainActor in
            applyDockIconVisibility()
            guard PermissionCenter.accessibilityGranted,
                  ScrollTool.current.enabled,
                  !ScrollEngine.shared.isRunning() else { return }
            ScrollEngine.shared.retry()
            _ = ScrollEngine.shared.apply(ScrollTool.current)
        }
    }

    @objc private func frontAppChanged(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        ScrollEngine.shared.setFrontmostBundleId(app?.bundleIdentifier)
    }

    @MainActor @objc private func statusIconVisibilityChanged(_ note: Notification) {
        if let hidden = note.userInfo?["hidden"] as? Bool {
            statusItem?.isVisible = !hidden
        } else {
            applyStatusIconVisibility()
        }
    }

    @MainActor @objc private func dockIconVisibilityChanged(_ note: Notification) {
        applyDockIconVisibility(activate: note.userInfo?["activate"] as? Bool == true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.applyDockIconVisibility()
        }
    }

    @MainActor private func applyStatusIconVisibility() {
        statusItem?.isVisible = !AppPreferences.hideStatusIcon
    }

    @MainActor private func applyDockIconVisibility(activate: Bool = false) {
        // 菜单栏和 Dock 至少保留一个入口，避免全部隐藏后无法重新打开。
        if AppPreferences.hideDockIcon, AppPreferences.hideStatusIcon {
            AppPreferences.hideStatusIcon = false
            statusItem?.isVisible = true
            NotificationCenter.default.post(
                name: .macToolsStatusIconVisibilityChanged,
                object: nil, userInfo: ["hidden": false])
        }
        let policy: NSApplication.ActivationPolicy =
            AppPreferences.hideDockIcon ? .accessory : .regular
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
        }
        if !AppPreferences.hideDockIcon {
            NSApp.unhide(nil)
            if activate { NSApp.activate(ignoringOtherApps: true) }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in
            for url in urls { SceneRouter.handle(url) }
        }
    }

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "wrench.and.screwdriver.fill",
                                     accessibilityDescription: "MacTools")
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: L10n.t("打开 MacTools", "Open MacTools"),
                                action: #selector(openMainWindow), keyEquivalent: "o"))
        for (index, tool) in ToolID.allCases.enumerated() {
            let item = NSMenuItem(title: tool.name,
                                  action: #selector(openTool(_:)), keyEquivalent: "")
            item.tag = index
            menu.addItem(item)
        }
        menu.addItem(.separator())
        for item in newFileMenuItems() { menu.addItem(item) }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L10n.t("退出", "Quit"),
                                action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        menu.items.forEach { $0.target = self }
        item.menu = menu
        statusItem = item
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        for item in newFileMenuItems() { menu.addItem(item) }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L10n.t("打开 MacTools", "Open MacTools"),
                                action: #selector(openMainWindow), keyEquivalent: ""))
        menu.items.forEach { $0.target = self }
        return menu
    }

    private func newFileMenuItems() -> [NSMenuItem] {
        var items = [NSMenuItem]()
        for (index, template) in FileTemplate.all.enumerated() {
            // 与 Finder 右键菜单一致：尊重用户在「新建文件」页隐藏的类型。
            guard SharedPreferences.isTemplateEnabled(template.id) else { continue }
            let item = NSMenuItem(title: L10n.t("在桌面新建 \(template.label)",
                                                "New \(template.label) on Desktop"),
                                  action: #selector(newFileOnDesktop(_:)),
                                  keyEquivalent: "")
            item.tag = index
            items.append(item)
        }
        if !items.isEmpty { items.append(.separator()) }
        items.append(NSMenuItem(title: L10n.t("新建文件到桌面…", "New File on Desktop…"),
                                action: #selector(newFilePanel), keyEquivalent: ""))
        items.append(NSMenuItem(title: L10n.t("新建文件到访达当前文件夹…", "New File in Front Finder Folder…"),
                                action: #selector(newFileInFinder), keyEquivalent: ""))
        for item in items { item.target = self }
        return items
    }

    @MainActor @objc private func openTool(_ sender: NSMenuItem) {
        guard let tool = ToolID.allCases[safe: sender.tag] else { return }
        NSApp.activate(ignoringOtherApps: true)
        AppState.shared.selection = .tool(tool)
    }

    @MainActor @objc private func openMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        AppState.shared.selection = .initial
    }

    @objc private func newFileOnDesktop(_ sender: NSMenuItem) {
        guard let template = FileTemplate.all[safe: sender.tag] else { return }
        Task { @MainActor in
            _ = try? await NewFileTool.create(templateID: template.id,
                                              filename: NewFileTool.defaultName,
                                              directory: NewFileTool.desktopURL)
        }
    }

    @MainActor @objc private func newFilePanel() {
        NewFilePanelLauncher.launch()
    }

    @MainActor @objc private func newFileInFinder() {
        var directory: URL?
        if case .success(let path) = FinderPath.frontWindowPath() {
            directory = URL(fileURLWithPath: path, isDirectory: true)
        }
        NewFilePanelLauncher.launch(directory: directory?.path)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - 新建文件面板启动器

enum NewFilePanelLauncher {
    static func launch(directory: String? = nil) {
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                guard let exe = Bundle.main.executableURL else { return }
                let p = Process()
                p.executableURL = exe
                var args = ["--new-file", "--choose"]
                if let directory { args += ["--dir", directory] }
                p.arguments = args
                try? p.run()
            }
        }
    }
}

// MARK: - 全局快捷键 ⌃⌥⌘N

private var newFileHotKeyRef: EventHotKeyRef?
private var newFileEventHandler: EventHandlerRef?

private enum NewFileHotKey {
    static func register() {
        let callback: EventHandlerUPP = { _, _, _ -> OSStatus in
            DispatchQueue.main.async { NewFilePanelLauncher.launch() }
            return noErr
        }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), callback, 1,
                            &spec, nil, &newFileEventHandler)
        var id = EventHotKeyID(signature: OSType(0x4D544C53), id: 1)
        RegisterEventHotKey(UInt32(kVK_ANSI_N),
                            UInt32(controlKey | optionKey | cmdKey),
                            id, GetApplicationEventTarget(), 0,
                            &newFileHotKeyRef)
    }
}
