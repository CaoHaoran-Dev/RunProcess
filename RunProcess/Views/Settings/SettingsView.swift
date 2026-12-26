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
        case .general:    return "gearshape"
        case .appearance: return "paintbrush"
        case .session:    return "terminal"
        case .paths:      return "folder"
        case .sudo:       return "lock.shield"
        case .aliases:    return "wand.and.stars"
        case .workflows:  return "doc.text.fill"
        case .remote:     return "server.rack"
        case .startup:    return "power"
        case .updates:    return "arrow.triangle.2.circlepath"
        }
    }

    /// 设置侧边栏/标题使用的填充变体，白色字形叠在彩色圆角底板上，
    /// 与系统「设置」的 SF Symbols 图标风格一致。
    var tileIcon: String {
        switch self {
        case .general:    return "gearshape.fill"
        case .appearance: return "paintbrush.fill"
        case .session:    return "terminal.fill"
        case .paths:      return "folder.fill"
        case .sudo:       return "lock.shield.fill"
        case .aliases:    return "wand.and.stars"
        case .workflows:  return "doc.text.fill"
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
    @State private var selected: SettingsCategory? = .general

    /// 列表允许暂时没有选中项，内容区兜底回 General。
    private var current: SettingsCategory { selected ?? .general }

    var body: some View {
        NavigationSplitView {
            List(selection: $selected) {
                ForEach(SettingsCategory.allCases) { category in
                    Label {
                        Text(category.title)
                    } icon: {
                        SettingsIconTile(
                            systemName: category.tileIcon,
                            color: category.iconColor,
                            size: 20)
                    }
                    .tag(category)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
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
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }
        .frame(minWidth: 680, minHeight: 480)
    }

    // 所有 Pane 共用的顶部「图标 + 标题 + 简介」头部。
    @ViewBuilder
    private func headerView(for category: SettingsCategory) -> some View {
        VStack(spacing: 10) {
            SettingsIconTile(
                systemName: category.tileIcon,
                color: category.iconColor,
                size: 56)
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

/// 系统「设置」风格图标：彩色圆角底板 + 白色 SF Symbol。
struct SettingsIconTile: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 20

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [color.opacity(0.95), color],
                    startPoint: .top,
                    endPoint: .bottom))
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: systemName)
                    .font(.system(
                        size: size * 0.56,
                        weight: .semibold,
                        design: .rounded))
                    .foregroundStyle(.white.opacity(0.96))
            }
            .shadow(
                color: .black.opacity(0.12),
                radius: max(0.5, size * 0.03),
                x: 0,
                y: max(0.25, size * 0.015))
    }
}
