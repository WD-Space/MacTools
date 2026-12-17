import Foundation
import SwiftUI
import AppKit

struct MainView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Theme.accentGradient)
                        Image(systemName: "wrench.and.screwdriver.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 30, height: 30)
                    Text("MacTools").font(.system(size: 15, weight: .bold, design: .rounded))
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 18)
                .padding(.bottom, 14)

                List(selection: $state.selection) {
                    Section(L10n.t("工具", "Tools")) {
                        ForEach(ToolID.allCases) { tool in
                            Label {
                                Text(tool.name)
                            } icon: {
                                Image(systemName: tool.icon)
                                    .foregroundStyle(Theme.toolColor(tool))
                            }
                            .tag(SidebarItem.tool(tool))
                        }
                    }
                    Section(L10n.t("系统", "System")) {
                        Label(L10n.t("配套应用", "Companion Apps"), systemImage: "square.stack.3d.up")
                            .tag(SidebarItem.companions)
                        Label(L10n.t("设置", "Settings"), systemImage: "gearshape")
                            .tag(SidebarItem.settings)
                        Label(L10n.t("关于", "About"), systemImage: "info.circle")
                            .tag(SidebarItem.about)
                    }
                }
                .listStyle(.sidebar)
            }
            .frame(minWidth: 180)
        } detail: {
            Group {
                switch state.selection ?? .initial {
                case .tool(let tool): view(for: tool)
                case .companions: CompanionAppsView()
                case .settings: SettingsView()
                case .about: AboutView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .transition(.opacity.combined(with: .move(edge: .top)))
            .animation(.easeOut(duration: 0.22), value: state.selection)
        }
        .navigationTitle(navigationTitle)
        .frame(minWidth: 820, minHeight: 560)
        .alert(L10n.t("出错了", "Something went wrong"), isPresented: Binding(
            get: { state.errorMessage != nil }, set: { if !$0 { state.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(state.errorMessage ?? "") }
    }

    @ViewBuilder
    private func view(for tool: ToolID) -> some View {
        switch tool {
        case .scroll: ScrollToolView().environmentObject(state)
        case .archive: ArchiveToolView().environmentObject(state)
        case .newfile: NewFileToolView().environmentObject(state)
        }
    }

    private var navigationTitle: String {
        switch state.selection ?? .initial {
        case .tool(let tool): return tool.name
        case .companions: return L10n.t("配套应用", "Companion Apps")
        case .settings: return L10n.t("设置", "Settings")
        case .about: return L10n.t("关于", "About")
        }
    }
}
