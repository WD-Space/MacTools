import Foundation
import SwiftUI
import AppKit

struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Theme.accentGradient)
                        Image(systemName: "wrench.and.screwdriver.fill")
                            .font(.system(size: 40, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 88, height: 88)
                    .shadow(color: Theme.accent.opacity(0.3), radius: 16, y: 6)
                    Text("MacTools").font(.system(size: 30, weight: .bold, design: .rounded))
                    Text(L10n.t("常用 Mac 工具，直接内置。", "Everyday Mac tools, built in."))
                        .font(.callout).foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 32)

                HStack(spacing: 14) {
                    AboutStat(value: "\(ToolID.allCases.count)", label: L10n.t("内置工具", "Tools"))
                    AboutStat(value: "0", label: L10n.t("第三方依赖", "Dependencies"))
                    AboutStat(value: "0", label: L10n.t("下载内容", "Downloads"))
                }

                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(L10n.t("关于这个应用", "About"), nil, systemImage: "info.circle")
                        Text(L10n.t("滚动方向、新建文件、解压，都是 App 自带能力，不需要下载任何命令行工具。",
                                    "Scroll direction, new file and unarchive are built in. No command-line tools are downloaded."))
                            .font(.callout).foregroundStyle(Theme.secondary)
                        Text(L10n.t("MIT。第三方许可证见 THIRD_PARTY_LICENSES/。",
                                    "MIT. Third-party licenses live in THIRD_PARTY_LICENSES/."))
                            .font(.caption).foregroundStyle(Theme.subtle)
                    }
                }
            }
            .padding(28)
        }
    }
}

private struct AboutStat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.accent)
            Text(label).font(.caption2).foregroundStyle(Theme.subtle)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.separator.opacity(0.5)))
    }
}
