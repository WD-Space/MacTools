import Foundation
import SwiftUI
import AppKit

struct NewFileToolView: View {
    @EnvironmentObject private var state: AppState
    @State private var extensionEnabled = false
    @State private var extensionStatus = ""
    @State private var extensionMessage = ""
    @State private var enabledTemplateIDs: [String] = SharedPreferences.enabledTemplateIDs
        ?? FileTemplate.all.map(\.id)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ToolHeader(title: ToolID.newfile.name, subtitle: ToolID.newfile.summary,
                            icon: ToolID.newfile.icon, color: Theme.toolColor(.newfile))

                Card(accent: extensionEnabled ? .green : .orange) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            Image(systemName: extensionEnabled ? "checkmark.circle.fill" : "exclamationmark.circle")
                                .font(.title2)
                                .foregroundStyle(extensionEnabled ? .green : .orange)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(L10n.t("访达右键菜单", "Finder right-click menu"))
                                    .font(.callout.weight(.semibold))
                                Text(extensionEnabled
                                     ? L10n.t("已启用：在桌面或访达文件夹空白处右键即可新建。",
                                              "Enabled: right-click any folder background to create a file.")
                                     : L10n.t("尚未启用：点下方按钮注册并启用。",
                                              "Not enabled: tap the button below to register and enable."))
                                    .font(.caption).foregroundStyle(Theme.subtle)
                            }
                            Spacer()
                            StatusPill(text: extensionEnabled
                                       ? L10n.t("已启用", "Enabled") : L10n.t("未启用", "Disabled"),
                                       color: extensionEnabled ? .green : .orange)
                        }
                        if !extensionStatus.isEmpty {
                            Text(extensionStatus)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(Theme.subtle)
                                .lineLimit(2)
                        }
                        if !extensionMessage.isEmpty {
                            Text(extensionMessage).font(.caption).foregroundStyle(Theme.secondary)
                        }
                        HStack(spacing: 10) {
                            Button(L10n.t("一键注册并启用", "Register & Enable")) {
                                Task.detached {
                                    let message = FinderExtensionSupport.install()
                                    await MainActor.run {
                                        extensionMessage = message
                                        checkExtension()
                                    }
                                }
                            }.buttonStyle(.borderedProminent)
                            Button(L10n.t("打开扩展设置", "Open Extensions Settings")) {
                                FinderExtensionSupport.openExtensionsSettings()
                            }
                            Button(L10n.t("重新检查", "Re-check")) { checkExtension() }
                        }
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(L10n.t("右键菜单显示的类型", "File types in right-click menu"),
                                     L10n.t("点选要显示的类型，取消勾选即在右键菜单中隐藏。",
                                            "Tap to show or hide a type in the Finder right-click menu."),
                                     systemImage: "doc.badge.plus", iconColor: Theme.toolColor(.newfile))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 12) {
                            ForEach(FileTemplate.all) { template in
                                let active = enabledTemplateIDs.contains(template.id)
                                Button { toggleTemplate(template.id) } label: {
                                    VStack(spacing: 6) {
                                        ZStack(alignment: .topTrailing) {
                                            Image(systemName: template.icon)
                                                .font(.title2)
                                                .foregroundStyle(active ? Theme.toolColor(.newfile) : Theme.subtle)
                                            if active {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.caption2)
                                                    .foregroundStyle(.green)
                                                    .offset(x: 8, y: -6)
                                            }
                                        }
                                        Text(template.label).font(.caption)
                                            .foregroundStyle(active ? .primary : Theme.secondary)
                                        Text(".\(template.ext)").font(.caption2).foregroundStyle(Theme.subtle)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 76)
                                    .background(RoundedRectangle(cornerRadius: 11)
                                        .fill(active ? Theme.toolColor(.newfile).opacity(0.10) : Theme.card))
                                    .overlay(RoundedRectangle(cornerRadius: 11)
                                        .stroke(active ? Theme.toolColor(.newfile).opacity(0.5) : Theme.separator,
                                                lineWidth: active ? 1.5 : 1))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(L10n.t("其他入口", "Other entries"), nil, systemImage: "command", iconColor: Theme.toolColor(.newfile))
                        HStack(spacing: 10) {
                            Button(L10n.t("打开模板面板…", "Open template panel…")) {
                                NewFilePanelLauncher.launch()
                            }
                            Text("⌃⌥⌘N").font(.system(.caption, design: .monospaced))
                            Spacer()
                        }
                        Text(L10n.t("也可以右键 Dock 上的 MacTools 图标。",
                                    "Right-click the MacTools Dock icon as well."))
                            .font(.caption).foregroundStyle(Theme.subtle)
                    }
                }
            }
            .padding(24)
        }
        .onAppear { checkExtension() }
    }

    private func checkExtension() {
        Task.detached {
            let enabled = FinderExtensionSupport.isEnabled()
            let status = FinderExtensionSupport.status()
            await MainActor.run {
                extensionEnabled = enabled
                extensionStatus = status
            }
        }
    }

    private func toggleTemplate(_ id: String) {
        if enabledTemplateIDs.contains(id) {
            // 至少保留一个，避免右键菜单完全没有类型。
            guard enabledTemplateIDs.count > 1 else { return }
            enabledTemplateIDs.removeAll { $0 == id }
        } else {
            enabledTemplateIDs.append(id)
        }
        SharedPreferences.enabledTemplateIDs = enabledTemplateIDs
    }
}
