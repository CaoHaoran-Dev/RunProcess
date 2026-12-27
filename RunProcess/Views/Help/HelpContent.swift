//
//  HelpContent.swift
//  RunProcess
//
//  Created by Haoran on 2026/10/3.
//

import SwiftUI

// MARK: - 内容分发

struct HelpContent: View {
    let topic: HelpTopic
    @ObservedObject private var themeStore = ThemeStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: topic.icon)
                    .font(.system(size: 22))
                    .foregroundColor(themeStore.theme.accentSwiftUIColor)
                Text(topic.title)
                    .font(.system(size: 24, weight: .semibold))
            }
            .padding(.bottom, 4)

            Divider()

            switch topic {
            case .overview:   OverviewSection()
            case .shortcuts:  ShortcutsSection()
            case .tips:       TipsSection()
            case .session:    SessionSection()
            case .pty:        PTYSection()
            case .sudo:       SudoSection()
            case .aliases:    AliasesSection()
            case .appearance: AppearanceSection()
            case .remote:     RemoteSection()
            }
        }
    }
}

// MARK: - 通用排版组件

private struct HelpH2: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold))
            .padding(.top, 8)
    }
}

private struct HelpP: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundColor(.primary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct HelpBullet: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•")
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            Text(text)
                .font(.system(size: 13))
                .foregroundColor(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

private struct KeyRow: View {
    let keys: String
    let desc: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(keys)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(.primary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .frame(width: 110, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(NSColor.controlBackgroundColor).opacity(0.6))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
                )
            Text(desc)
                .font(.system(size: 13))
                .foregroundColor(.primary)
            Spacer(minLength: 0)
        }
    }
}

private struct CodeBlock: View {
    let code: String
    init(_ code: String) { self.code = code }
    var body: some View {
        Text(code)
            .font(.system(size: 12, design: .monospaced))
            .foregroundColor(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(NSColor.controlBackgroundColor).opacity(0.5))
            )
    }
}

// MARK: - 各章节内容

private struct OverviewSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HelpP(NSLocalizedString("help.overview.p1", comment: ""))
            HelpP(NSLocalizedString("help.overview.p2", comment: ""))

            HelpH2(NSLocalizedString("help.overview.quick", comment: ""))
            KeyRow(keys: "⌘⌥R", desc: NSLocalizedString("help.shortcut.toggle", comment: ""))
            KeyRow(keys: "⌘N", desc: NSLocalizedString("help.shortcut.new", comment: ""))
            KeyRow(keys: "⌘H", desc: NSLocalizedString("help.shortcut.history", comment: "")) // 改为 H
            KeyRow(keys: "⌘R", desc: NSLocalizedString("help.shortcut.rerun", comment: ""))   // 新增 R
            KeyRow(keys: "⌘,", desc: NSLocalizedString("help.shortcut.settings", comment: ""))
            KeyRow(keys: "⌘I", desc: NSLocalizedString("help.shortcut.pty", comment: ""))
            KeyRow(keys: "Enter", desc: NSLocalizedString("help.shortcut.enter", comment: ""))
            KeyRow(keys: "Shift+Enter", desc: NSLocalizedString("help.shortcut.newline", comment: ""))
            KeyRow(keys: "Tab", desc: NSLocalizedString("help.shortcut.complete", comment: ""))
            KeyRow(keys: "↑ ↓", desc: NSLocalizedString("help.shortcut.navigate", comment: ""))
        }
    }
}

private struct ShortcutsSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HelpH2(NSLocalizedString("help.shortcuts.global", comment: ""))
            KeyRow(keys: "⌘⌥R", desc: NSLocalizedString("help.shortcut.toggle", comment: ""))
            KeyRow(keys: "⌘N", desc: NSLocalizedString("help.shortcut.new", comment: ""))
            KeyRow(keys: "⌘H", desc: NSLocalizedString("help.shortcut.history", comment: "")) // 改为 H
            KeyRow(keys: "⌘R", desc: NSLocalizedString("help.shortcut.rerun", comment: ""))   // 新增 R
            KeyRow(keys: "⌘,", desc: NSLocalizedString("help.shortcut.settings", comment: ""))
            KeyRow(keys: "⌘W", desc: NSLocalizedString("help.shortcut.hide", comment: ""))
            KeyRow(keys: "⌘Q", desc: NSLocalizedString("help.shortcut.quit", comment: ""))

            HelpH2(NSLocalizedString("help.shortcuts.input", comment: ""))
            KeyRow(keys: "⌘I", desc: NSLocalizedString("help.shortcut.pty", comment: ""))
            KeyRow(keys: "Enter", desc: NSLocalizedString("help.shortcut.enter", comment: ""))
            KeyRow(keys: "Shift+Enter", desc: NSLocalizedString("help.shortcut.newline", comment: ""))
            KeyRow(keys: "Tab", desc: NSLocalizedString("help.shortcut.complete", comment: ""))
            KeyRow(keys: "↑ ↓", desc: NSLocalizedString("help.shortcut.navigate", comment: ""))

            HelpP(NSLocalizedString("help.shortcuts.note", comment: ""))
        }
    }
}

private struct TipsSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HelpH2(NSLocalizedString("help.tip.drag.title", comment: ""))
            HelpP(NSLocalizedString("help.tip.drag.desc", comment: ""))

            HelpH2(NSLocalizedString("help.tip.app.title", comment: ""))
            HelpP(NSLocalizedString("help.tip.app.desc", comment: ""))
            CodeBlock("/Applications/Safari.app")
            HelpP(NSLocalizedString("help.tip.app.example", comment: ""))

            HelpH2(NSLocalizedString("help.tip.multiline.title", comment: ""))
            HelpP(NSLocalizedString("help.tip.multiline.desc", comment: ""))
        }
    }
}

private struct SessionSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HelpP(NSLocalizedString("help.session.desc", comment: ""))
            HelpBullet(NSLocalizedString("help.session.bullet1", comment: ""))
            HelpBullet(NSLocalizedString("help.session.bullet2", comment: ""))
            HelpBullet(NSLocalizedString("help.session.bullet3", comment: ""))

            HelpH2(NSLocalizedString("help.session.example", comment: ""))
            CodeBlock("cd ~/Projects\ngit status")
            HelpP(NSLocalizedString("help.session.example.desc", comment: ""))
        }
    }
}

private struct PTYSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HelpP(NSLocalizedString("help.pty.desc", comment: ""))
            HelpBullet(NSLocalizedString("help.pty.bullet1", comment: ""))
            HelpBullet(NSLocalizedString("help.pty.bullet2", comment: ""))
            HelpBullet(NSLocalizedString("help.pty.bullet3", comment: ""))

            HelpH2(NSLocalizedString("help.pty.force.title", comment: ""))
            HelpP(NSLocalizedString("help.pty.force.desc", comment: ""))
        }
    }
}

private struct SudoSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HelpP(NSLocalizedString("help.sudo.desc", comment: ""))
            HelpBullet(NSLocalizedString("help.sudo.bullet1", comment: ""))
            HelpBullet(NSLocalizedString("help.sudo.bullet2", comment: ""))
            HelpBullet(NSLocalizedString("help.sudo.bullet3", comment: ""))
        }
    }
}

private struct AliasesSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HelpP(NSLocalizedString("help.aliases.desc", comment: ""))

            HelpH2(NSLocalizedString("help.aliases.defaults", comment: ""))
            CodeBlock("""
            gs    → git status
            gp    → git pull --rebase
            ll    → ls -lah
            serve → python3 -m http.server 8000
            """)

            HelpH2(NSLocalizedString("help.aliases.custom", comment: ""))
            HelpP(NSLocalizedString("help.aliases.custom.desc", comment: ""))
            CodeBlock("~/Library/Application Support/RunProcess/aliases.yml")

            HelpH2(NSLocalizedString("help.aliases.keep.title", comment: ""))
            HelpP(NSLocalizedString("help.aliases.keep.desc", comment: ""))
        }
    }
}

private struct AppearanceSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HelpP(NSLocalizedString("help.appearance.desc", comment: ""))

            HelpH2(NSLocalizedString("help.appearance.theme.title", comment: ""))
            HelpP(NSLocalizedString("help.appearance.theme.desc", comment: ""))

            HelpH2(NSLocalizedString("help.appearance.window.title", comment: ""))
            HelpP(NSLocalizedString("help.appearance.window.desc", comment: ""))
            HelpBullet(NSLocalizedString("help.appearance.none", comment: ""))
            HelpBullet(NSLocalizedString("help.appearance.frosted", comment: ""))
            HelpBullet(NSLocalizedString("help.appearance.liquid", comment: ""))
            HelpP(NSLocalizedString("help.appearance.note", comment: ""))

            HelpH2(NSLocalizedString("help.appearance.text.title", comment: ""))
            HelpP(NSLocalizedString("help.appearance.text.desc", comment: ""))

            HelpH2(NSLocalizedString("help.appearance.terminal.title", comment: ""))
            HelpP(NSLocalizedString("help.appearance.terminal.desc", comment: ""))

            HelpH2(NSLocalizedString("help.appearance.layout.title", comment: ""))
            HelpP(NSLocalizedString("help.appearance.layout.desc", comment: ""))

            HelpP(NSLocalizedString("help.appearance.moved", comment: ""))
        }
    }
}

// MARK: - 远程执行（仅预览版）

private struct RemoteSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HelpP(NSLocalizedString("help.remote.desc", comment: ""))

            HelpH2(NSLocalizedString("help.remote.host.title", comment: ""))
            HelpP(NSLocalizedString("help.remote.host.desc", comment: ""))

            HelpH2(NSLocalizedString("help.remote.pair.title", comment: ""))
            HelpP(NSLocalizedString("help.remote.pair.desc", comment: ""))

            HelpH2(NSLocalizedString("help.remote.run.title", comment: ""))
            HelpP(NSLocalizedString("help.remote.run.desc", comment: ""))

            HelpH2(NSLocalizedString("help.remote.permissions.title", comment: ""))
            HelpP(NSLocalizedString("help.remote.permissions.desc", comment: ""))

            HelpH2(NSLocalizedString("help.remote.env.title", comment: ""))
            HelpP(NSLocalizedString("help.remote.env.desc", comment: ""))

            HelpH2(NSLocalizedString("help.remote.root.title", comment: ""))
            HelpP(NSLocalizedString("help.remote.root.desc", comment: ""))

            HelpH2(NSLocalizedString("help.remote.audit.title", comment: ""))
            HelpP(NSLocalizedString("help.remote.audit.desc", comment: ""))

            HelpH2(NSLocalizedString("help.remote.reconnect.title", comment: ""))
            HelpP(NSLocalizedString("help.remote.reconnect.desc", comment: ""))
        }
    }
}
