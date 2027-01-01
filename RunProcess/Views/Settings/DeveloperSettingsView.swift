//
//  DeveloperSettingsView.swift
//  RunProcess
//
//  通过菜单栏按住 Option 点击「设置」进入的开发与调试窗口。
//

import SwiftUI

// MARK: - 分类

enum DeveloperSettingsCategory: String, CaseIterable, Identifiable {
    case overview
    case execution
    case plugins
    case advanced
    case tools
    case storage
    case dangerZone

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return NSLocalizedString("developer.category.overview", comment: "")
        case .execution: return NSLocalizedString("developer.category.execution", comment: "")
        case .plugins:   return NSLocalizedString("developer.category.plugins", comment: "")
        case .advanced: return NSLocalizedString("developer.category.advanced", comment: "")
        case .tools:    return NSLocalizedString("developer.category.tools", comment: "")
        case .storage:  return NSLocalizedString("developer.category.storage", comment: "")
        case .dangerZone: return NSLocalizedString("developer.category.dangerZone", comment: "")
        }
    }

    var icon: String {
        switch self {
        case .overview: return "wrench.and.screwdriver"
        case .execution: return "slider.horizontal.3"
        case .plugins:   return "puzzlepiece.extension"
        case .advanced: return "gearshape.2"
        case .tools:    return "ladybug"
        case .storage:  return "externaldrive"
        case .dangerZone: return "exclamationmark.triangle"
        }
    }

    var iconColor: Color {
        switch self {
        case .overview: return .gray
        case .execution: return .indigo
        case .plugins:   return .blue
        case .advanced: return .purple
        case .tools:    return .orange
        case .storage:  return .teal
        case .dangerZone: return .red
        }
    }

    var subtitle: String {
        switch self {
        case .overview: return NSLocalizedString("developer.overview.subtitle", comment: "")
        case .execution: return NSLocalizedString("developer.execution.subtitle", comment: "")
        case .plugins:   return NSLocalizedString("developer.plugins.subtitle", comment: "")
        case .advanced: return NSLocalizedString("developer.advanced.subtitle", comment: "")
        case .tools:    return NSLocalizedString("developer.tools.subtitle", comment: "")
        case .storage:  return NSLocalizedString("developer.storage.subtitle", comment: "")
        case .dangerZone: return NSLocalizedString("developer.danger.subtitle", comment: "")
        }
    }
}

// MARK: - 主视图

struct DeveloperSettingsView: View {
    @ObservedObject private var themeStore = ThemeStore.shared
    @State private var selected: DeveloperSettingsCategory? = .overview
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    private var current: DeveloperSettingsCategory { selected ?? .overview }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            List(selection: $selected) {
                ForEach(DeveloperSettingsCategory.allCases) { category in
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
            Form {
                Section {
                    headerView(for: current)
                        .listRowBackground(Color.clear)
                }

                switch current {
                case .overview: DeveloperOverviewPane()
                case .execution: DeveloperExecutionPane()
                case .plugins:   DeveloperPluginPane()
                case .advanced: DeveloperAdvancedPane()
                case .tools:    DeveloperToolsPane()
                case .storage:  DeveloperStoragePane()
                case .dangerZone: DeveloperDangerZonePane()
                }
            }
            .formStyle(.grouped)
            .frame(maxWidth: .infinity)
            .navigationTitle(NSLocalizedString("window.developer.title", comment: ""))
        }
        .frame(minWidth: columnVisibility == .detailOnly ? 460 : 620, minHeight: 460)
        .tint(themeStore.theme.accentSwiftUIColor)
    }

    @ViewBuilder
    private func headerView(for category: DeveloperSettingsCategory) -> some View {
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
