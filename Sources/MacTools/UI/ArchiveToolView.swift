import Foundation
import SwiftUI
import AppKit

struct ArchiveToolView: View {
    @EnvironmentObject private var state: AppState
    @State private var input = ""
    @State private var output = ""
    @State private var log = ""
    @State private var running = false
    @State private var notice: (String, Bool)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ToolHeader(title: ToolID.archive.name, subtitle: ToolID.archive.summary,
                            icon: ToolID.archive.icon, color: Theme.toolColor(.archive))
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        FileDropZone(path: $input,
                                     placeholder: L10n.t("拖入 .zip / .tar.gz / .rar …", "Drop a .zip / .tar.gz / .rar …"),
                                     allowedExtensions: ArchiveTool.acceptedExtensions)
                        HStack {
                            Text(L10n.t("解压到", "Extract to")).font(.callout)
                            TextField(L10n.t("默认：压缩包所在目录", "Default: archive's folder"), text: $output)
                                .textFieldStyle(.roundedBorder)
                            Button(L10n.t("选择…", "Choose…")) {
                                if let path = FilePickers.pickFolder() { output = path }
                            }.controlSize(.small)
                        }
                        HStack(spacing: 12) {
                            Button { run(list: false) } label: {
                                Label(L10n.t("解压", "Extract"), systemImage: "arrow.down.doc")
                            }.buttonStyle(.borderedProminent).disabled(input.isEmpty || running)
                            Button { run(list: true) } label: {
                                Label(L10n.t("查看内容", "List"), systemImage: "list.bullet")
                            }.disabled(input.isEmpty || running)
                            if running { ProgressView().controlSize(.small) }
                            Spacer()
                        }
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(L10n.t("支持的格式", "Supported formats"),
                                     L10n.t("zip / tar / gz 用系统自带命令；rar / 7z 复用本机工具，不下载、不打包。",
                                            "zip / tar / gz use built-in tools; rar / 7z reuse local ones. Nothing is downloaded or bundled."),
                                     systemImage: "shippingbox", iconColor: Theme.toolColor(.archive))

                        HStack(spacing: 8) {
                            FormatTag(text: ".zip", ready: FileManager.default.isExecutableFile(atPath: SystemBinaries.unzip))
                            FormatTag(text: ".tar / .gz", ready: FileManager.default.isExecutableFile(atPath: SystemBinaries.tar))
                            FormatTag(text: ".rar", ready: ArchiveTool.hasLocalBinary(["unar", "lsar", "unrar"]))
                            FormatTag(text: ".7z", ready: ArchiveTool.hasLocalBinary(["7zz", "7z"]))
                        }
                    }
                }
                if let notice {
                    Text(notice.0).font(.callout).foregroundStyle(notice.1 ? .green : .red)
                }
                LogView(text: log)
            }
            .padding(24)
        }
    }

    private func run(list: Bool) {
        running = true
        Task {
            do {
                let result = list ? try await ArchiveTool.list(input: input)
                                  : try await ArchiveTool.extract(input: input, output: output)
                log = result.log.isEmpty ? result.summary : "\(result.summary)\n\(result.log)"
                notice = (result.summary, result.ok)
            } catch {
                log = error.localizedDescription
                notice = (error.localizedDescription, false)
            }
            running = false
        }
    }
}
