//
//  HelpTopic.swift
//  RunProcess
//
//  Created by Haoran on 2026/10/3.
//

import Foundation

// MARK: - Topic 数据

enum HelpTopic: String, CaseIterable, Identifiable {
    case overview
    case shortcuts
    case tips
    case session
    case pty
    case sudo
    case aliases
    case appearance
    case remote

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview:   return NSLocalizedString("help.topic.overview", comment: "")
        case .shortcuts:  return NSLocalizedString("help.topic.shortcuts", comment: "")
        case .tips:       return NSLocalizedString("help.topic.tips", comment: "")
        case .session:    return NSLocalizedString("help.topic.session", comment: "")
        case .pty:        return NSLocalizedString("help.topic.pty", comment: "")
        case .sudo:       return NSLocalizedString("help.topic.sudo", comment: "")
        case .aliases:    return NSLocalizedString("help.topic.aliases", comment: "")
        case .appearance: return NSLocalizedString("help.topic.appearance", comment: "")
        case .remote:     return NSLocalizedString("help.topic.remote", comment: "")
        }
    }

    var icon: String {
        switch self {
        case .overview:   return "book"
        case .shortcuts:  return "keyboard"
        case .tips:       return "lightbulb"
        case .session:    return "terminal"
        case .pty:        return "chevron.left.forwardslash.chevron.right"
        case .sudo:       return "lock.shield"
        case .aliases:    return "wand.and.stars"
        case .appearance: return "paintbrush"
        case .remote:     return "server.rack"
        }
    }

    /// 该主题对应的全文，用于搜索
    var searchableText: String {
        let keys: [String]
        switch self {
        case .overview:
            keys = [
                "help.overview.p1",
                "help.overview.p2",
                "help.overview.quick",
                "help.shortcut.toggle",
                "help.shortcut.new",
                "help.shortcut.history",
                "help.shortcut.rerun", // 👈 新增
                "help.shortcut.settings",
                "help.shortcut.pty",
                "help.shortcut.enter",
                "help.shortcut.newline",
                "help.shortcut.complete",
                "help.shortcut.navigate",
            ]
        case .shortcuts:
            keys = [
                "help.shortcuts.global",
                "help.shortcut.toggle",
                "help.shortcut.new",
                "help.shortcut.history",
                "help.shortcut.rerun", // 👈 新增
                "help.shortcut.settings",
                "help.shortcut.pty",
                "help.shortcut.hide",
                "help.shortcut.quit",
                "help.shortcuts.input",
                "help.shortcut.enter",
                "help.shortcut.newline",
                "help.shortcut.complete",
                "help.shortcut.navigate",
                "help.shortcuts.note",
            ]
        case .tips:
            keys = [
                "help.tip.drag.title",
                "help.tip.drag.desc",
                "help.tip.app.title",
                "help.tip.app.desc",
                "help.tip.app.example",
                "help.tip.multiline.title",
                "help.tip.multiline.desc",
            ]
        case .session:
            keys = [
                "help.session.desc",
                "help.session.bullet1",
                "help.session.bullet2",
                "help.session.bullet3",
                "help.session.example",
                "help.session.example.desc",
            ]
        case .pty:
            keys = [
                "help.pty.desc",
                "help.pty.bullet1",
                "help.pty.bullet2",
                "help.pty.bullet3",
                "help.pty.force.title",
                "help.pty.force.desc",
            ]
        case .sudo:
            keys = [
                "help.sudo.desc",
                "help.sudo.bullet1",
                "help.sudo.bullet2",
                "help.sudo.bullet3",
            ]
        case .aliases:
            keys = [
                "help.aliases.desc",
                "help.aliases.defaults",
                "help.aliases.custom",
                "help.aliases.custom.desc",
                "help.aliases.keep.title",
                "help.aliases.keep.desc",
            ]
        case .appearance:
            keys = [
                "help.appearance.desc",
                "help.appearance.theme.title",
                "help.appearance.theme.desc",
                "help.appearance.window.title",
                "help.appearance.window.desc",
                "help.appearance.none",
                "help.appearance.frosted",
                "help.appearance.liquid",
                "help.appearance.note",
                "help.appearance.text.title",
                "help.appearance.text.desc",
                "help.appearance.terminal.title",
                "help.appearance.terminal.desc",
                "help.appearance.layout.title",
                "help.appearance.layout.desc",
                "help.appearance.moved",
            ]
        case .remote:
            keys = [
                "help.remote.desc",
                "help.remote.host.title",
                "help.remote.host.desc",
                "help.remote.pair.title",
                "help.remote.pair.desc",
                "help.remote.run.title",
                "help.remote.run.desc",
                "help.remote.permissions.title",
                "help.remote.permissions.desc",
                "help.remote.env.title",
                "help.remote.env.desc",
                "help.remote.root.title",
                "help.remote.root.desc",
                "help.remote.audit.title",
                "help.remote.audit.desc",
                "help.remote.reconnect.title",
                "help.remote.reconnect.desc",
            ]
        }

        return keys
            .map { NSLocalizedString($0, comment: "") }
            .joined(separator: " ")
    }

    /// 是否匹配搜索词（标题或内容）
    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        if title.localizedCaseInsensitiveContains(q) { return true }
        return searchableText.localizedCaseInsensitiveContains(q)
    }

    /// 命中的片段（用于侧边栏下方预览）
    func snippet(for query: String) -> String? {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return nil }
        if title.localizedCaseInsensitiveContains(q) { return nil }

        let text = searchableText
        guard let range = text.range(of: q, options: .caseInsensitive) else { return nil }

        // 取前后各 30 个字符
        let start = text.index(range.lowerBound, offsetBy: -30, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: 30, limitedBy: text.endIndex) ?? text.endIndex
        var snippet = String(text[start..<end])

        if start != text.startIndex { snippet = "…" + snippet }
        if end != text.endIndex { snippet = snippet + "…" }
        return snippet
    }
}
