//
//  SettingsView.swift
//  RunProcess
//
//  Created by Haoran on 2026/10/18.
//

import SwiftUI

// MARK: - 分类

enum SettingsCategory: String, CaseIterable, Identifiable {
    case general
    case appearance
    case session
    case paths
    case sudo
    case aliases
    case workflows
    case remote
    case startup
    case updates

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general:    return NSLocalizedString("settings.category.general", comment: "")
        case .appearance: return NSLocalizedString("settings.category.appearance", comment: "")
        case .session:    return NSLocalizedString("settings.category.session", comment: "")
        case .paths:      return NSLocalizedString("settings.category.paths", comment: "")
        case .sudo:       return NSLocalizedString("settings.category.sudo", comment: "")
        case .aliases:    return NSLocalizedString("settings.category.aliases", comment: "")
        case .workflows:  return NSLocalizedString("settings.category.workflows", comment: "")
        case .remote:     return NSLocalizedString("settings.category.remote", comment: "")
        case .startup:    return NSLocalizedString("settings.category.startup", comment: "")
        case .updates:    return NSLocalizedString("settings.category.updates", comment: "")
        }
    }

    var icon: String {
        switch self {
        case .general:    return "gear"
        case .appearance: return "paintbrush"
        case .session:    return "terminal"
        case .paths:      return "folder"
        case .sudo:       return "lock.shield"
        case .aliases:    return "wand.and.stars"
        case .workflows:  return "doc.text"
        case .remote:     return "server.rack"
        case .startup:    return "power"
        case .updates:    return "arrow.triangle.2.circlepath"
        }
    }

    var iconColor: Color {
        switch self {
        case .general:    return .gray
        case .appearance: return .blue
        case .session:    return .indigo
        case .paths:      return .teal
        case .sudo:       return .red
        case .aliases:    return .purple
        case .workflows:  return .blue
        case .remote:     return .green
        case .startup:    return .orange
        case .updates:    return .green
        }
    }

    var subtitle: String {
        switch self {
        case .general:    return NSLocalizedString("settings.general.subtitle", comment: "")
        case .appearance: return NSLocalizedString("settings.appearance.subtitle", comment: "")
        case .session:    return NSLocalizedString("settings.session.subtitle", comment: "")
        case .paths:      return NSLocalizedString("settings.paths.subtitle", comment: "")
        case .sudo:       return NSLocalizedString("settings.sudo.subtitle", comment: "")
        case .aliases:    return NSLocalizedString("settings.aliases.subtitle", comment: "")
        case .workflows:  return NSLocalizedString("settings.workflows.subtitle", comment: "")
        case .remote:     return NSLocalizedString("settings.remote.subtitle", comment: "")
        case .startup:    return NSLocalizedString("settings.startup.subtitle", comment: "")
        case .updates:    return NSLocalizedString("settings.updates.subtitle", comment: "")
        }
    }
}

// MARK: - 主视图

struct SettingsView: View {
    @ObservedObject private var themeStore = ThemeStore.shared
    @State private var selected: SettingsCategory? = .general
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var navigationPath: [SettingsSubpage] = []

    /// 列表允许暂时没有选中项，内容区兜底回 General。
    private var current: SettingsCategory { selected ?? .general }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            List(selection: $selected) {
                ForEach(SettingsCategory.allCases) { category in
                    Label {
                        Text(category.title)
                    } icon: {
                        Image(systemName: category.icon)
                            .foregroundStyle(category.iconColor)
                    }
                    .tag(category)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 170, ideal: 200, max: 240)
        } detail: {
            NavigationStack(path: $navigationPath) {
                Form {
                    Section {
                        headerView(for: current)
                            .listRowBackground(Color.clear)
                    }

                    switch current {
                    case .general:    GeneralPane()
                    case .appearance: AppearancePane()
                    case .session:    SessionPane()
                    case .paths:      PathsPane()
                    case .sudo:       SudoPane()
                    case .aliases:    AliasesPane()
                    case .workflows:  WorkflowsPane()
                    case .remote:     RemoteHostsPane()
                    case .startup:    StartupPane()
                    case .updates:    UpdatesPane()
                    }
                }
                .formStyle(.grouped)
                // 跟随详情栏宽度伸缩，不再固定 540 上限；窗口变窄时由
                // NavigationSplitView 与下面的最小宽度兜底。
                .frame(maxWidth: .infinity)
                .navigationTitle(NSLocalizedString("window.settings.title", comment: ""))
                .navigationDestination(for: SettingsSubpage.self) { subpage in
                    if subpage == .themePalette {
                        ThemePaletteView()
                    } else {
                        RemoteSubpageView(subpage: subpage)
                    }
                }
            }
        }
        // 隐藏边栏后内容只占详情列，窗口最小宽度相应收窄。
        .frame(minWidth: columnVisibility == .detailOnly ? 460 : 620, minHeight: 460)
        .tint(themeStore.theme.accentSwiftUIColor)
        .onChange(of: selected) { _ in
            navigationPath.removeAll()
        }
    }

    // 所有 Pane 共用的顶部「图标 + 标题 + 简介」头部。
    @ViewBuilder
    private func headerView(for category: SettingsCategory) -> some View {
        VStack(spacing: 10) {
            Image(systemName: category.icon)
                .font(.system(size: 48, weight: .light))
                .foregroundColor(category.iconColor)
                .frame(height: 64)

            Text(category.title)
                .font(.system(size: 20, weight: .semibold))

            Text(category.subtitle)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
    }
}
