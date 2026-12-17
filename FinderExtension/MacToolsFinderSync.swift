import Cocoa
import FinderSync

/// 独立编译单元，不引用主 App 的 L10n，避免把整个 App 拖进扩展 target。
private enum LabelText {
    static func t(_ zh: String, _ en: String) -> String {
        Locale.preferredLanguages.first?.hasPrefix("zh") == true ? zh : en
    }
}

/// 只读主 App 标准偏好域（entitlements 已声明 read-only 例外）。
private enum SharedPrefs {
    static var enabledTemplateIDs: [String]? {
        UserDefaults.standard.stringArray(forKey: "MacTools.EnabledTemplates")
    }
    static func isEnabled(_ id: String) -> Bool {
        guard let enabled = enabledTemplateIDs else { return true }
        return enabled.contains(id)
    }
}

/// Finder Sync 扩展：文件夹空白处与工具栏「新建文件」，以及「复制路径」。
///
/// 沙箱内的扩展不直接写文件，只把当前目录与模板 ID 通过 `mactool://newfile`
/// 交给未沙箱化的主 App 落盘。复制路径只写剪贴板，不需要任何额外授权。
@objc(MacToolsFinderSync)
final class MacToolsFinderSync: FIFinderSync {

    private struct Template {
        let id: String
        let title: String
        let symbol: String
    }

    private struct MenuAction {
        let directory: String
        let template: String
        let paths: [String]
    }

    /// 与内置新建文件模板 ID 保持一致。
    private let templates: [Template] = [
        Template(id: "txt", title: LabelText.t("文本文档", "Text Document"), symbol: "doc.text"),
        Template(id: "md", title: "Markdown", symbol: "doc.richtext"),
        Template(id: "json", title: "JSON", symbol: "curlybraces"),
        Template(id: "py", title: "Python", symbol: "chevron.left.forwardslash.chevron.right"),
        Template(id: "sh", title: "Shell Script", symbol: "terminal"),
        Template(id: "plist", title: "Plist", symbol: "list.bullet")
    ]

    /// Finder 的 NSMenuItem 不能携带自定义对象，用临时 tag 绑定这次菜单的数据。
    private var actions: [Int: MenuAction] = [:]
    private var nextTag = 1
    private let lock = NSLock()

    override init() {
        super.init()
        updateVolumes()
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(updateVolumes),
                           name: NSWorkspace.didMountNotification, object: nil)
        center.addObserver(self, selector: #selector(updateVolumes),
                           name: NSWorkspace.didUnmountNotification, object: nil)
    }

    @objc private func updateVolumes() {
        var urls = Set(FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil, options: .skipHiddenVolumes) ?? [])
        urls.insert(URL(fileURLWithPath: "/", isDirectory: true))
        FIFinderSyncController.default().directoryURLs = urls
    }

    override var toolbarItemName: String { LabelText.t("新建文件", "New File") }

    override var toolbarItemToolTip: String {
        LabelText.t("MacTools · 在当前文件夹新建文件", "MacTools · New file in this folder")
    }

    override var toolbarItemImage: NSImage {
        MenuIcon.make("doc.badge.plus") ?? NSImage()
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind == .contextualMenuForContainer
              || menuKind == .contextualMenuForItems
              || menuKind == .toolbarItemMenu else { return nil }

        lock.lock()
        actions.removeAll(keepingCapacity: true)
        nextTag = 1
        lock.unlock()

        let controller = FIFinderSyncController.default()
        let target = controller.targetedURL()
        let menu = NSMenu()

        if menuKind != .contextualMenuForItems, let target, target.isFileURL {
            let entry = menu.addItem(withTitle: LabelText.t("新建文件", "New File"),
                                     action: nil, keyEquivalent: "")
            entry.image = MenuIcon.make("doc.badge.plus")
            entry.submenu = templateMenu(for: target)
        }

        if menuKind != .toolbarItemMenu {
            let paths: [String]
            if menuKind == .contextualMenuForContainer {
                paths = target?.isFileURL == true ? [target!.path] : []
            } else {
                paths = (controller.selectedItemURLs() ?? []).map(\.path)
            }
            if !paths.isEmpty, let tag = bind(directory: target?.path ?? "",
                                              template: "", paths: paths) {
                let title = menuKind == .contextualMenuForContainer
                    ? LabelText.t("复制当前文件夹路径", "Copy Folder Path")
                    : LabelText.t("复制路径", "Copy Path")
                let item = menu.addItem(withTitle: title,
                                        action: #selector(copyPaths(_:)), keyEquivalent: "")
                item.target = self
                item.image = MenuIcon.make("doc.on.doc")
                item.tag = tag
            }
        }

        return menu.items.isEmpty ? nil : menu
    }

    private func templateMenu(for target: URL) -> NSMenu {
        let menu = NSMenu()
        for template in templates where SharedPrefs.isEnabled(template.id) {
            let item = menu.addItem(withTitle: template.title,
                                    action: #selector(createFile(_:)), keyEquivalent: "")
            item.target = self
            item.image = MenuIcon.make(template.symbol)
            if let tag = bind(directory: target.path, template: template.id, paths: []) {
                item.tag = tag
            }
        }
        menu.addItem(.separator())
        let choose = menu.addItem(withTitle: LabelText.t("选择模板…", "Choose template…"),
                                  action: #selector(chooseTemplate(_:)), keyEquivalent: "")
        choose.target = self
        choose.image = MenuIcon.make("ellipsis.circle")
        if let tag = bind(directory: target.path, template: "", paths: []) {
            choose.tag = tag
        }
        return menu
    }

    private func bind(directory: String, template: String, paths: [String]) -> Int? {
        lock.lock(); defer { lock.unlock() }
        guard nextTag < Int(Int32.max) else { return nil }
        let tag = nextTag
        nextTag += 1
        actions[tag] = MenuAction(directory: directory, template: template, paths: paths)
        return tag
    }

    private func take(_ tag: Int) -> MenuAction? {
        lock.lock(); defer { lock.unlock() }
        return actions.removeValue(forKey: tag)
    }

    @objc private func createFile(_ sender: NSMenuItem) {
        guard let action = take(sender.tag), !action.template.isEmpty else { return }
        guard let current = FIFinderSyncController.default().targetedURL(),
              current.isFileURL, current.path == action.directory else { return }
        open(url: request(dir: action.directory, template: action.template, choose: false))
    }

    @objc private func chooseTemplate(_ sender: NSMenuItem) {
        guard let action = take(sender.tag) else { return }
        guard let current = FIFinderSyncController.default().targetedURL(),
              current.isFileURL, current.path == action.directory else { return }
        open(url: request(dir: action.directory, template: "", choose: true))
    }

    @objc private func copyPaths(_ sender: NSMenuItem) {
        guard let action = take(sender.tag), !action.paths.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(action.paths.joined(separator: "\n"), forType: .string)
    }

    private func request(dir: String, template: String, choose: Bool) -> URL? {
        guard var components = URLComponents(string: "mactool://newfile") else { return nil }
        var items = [URLQueryItem(name: "dir", value: dir)]
        if !template.isEmpty {
            items.append(URLQueryItem(name: "template", value: template))
        }
        if choose {
            items.append(URLQueryItem(name: "choose", value: "1"))
        }
        components.queryItems = items
        return components.url
    }

    private func open(url: URL?) {
        guard let url else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open(url, configuration: configuration, completionHandler: nil)
    }
}
