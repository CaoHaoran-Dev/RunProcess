//
//  CommandAlias.swift
//  RunProcess
//
//  Created by Haoran on 2026/10/3.
//

import Foundation
import Yams

nonisolated struct CommandAlias: Codable, Identifiable, Equatable {
    var id: String { name }
    let name: String
    let expansion: String
    /// 执行时输入框 / 历史是否保留别名而不显示展开结果。
    let keepAliasOnExecute: Bool

    init(name: String, expansion: String, keepAliasOnExecute: Bool = false) {
        self.name = name
        self.expansion = expansion
        self.keepAliasOnExecute = keepAliasOnExecute
    }

    private enum CodingKeys: String, CodingKey {
        case name, expansion, keepAliasOnExecute
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        expansion = try container.decode(String.self, forKey: .expansion)
        keepAliasOnExecute = try container.decodeIfPresent(Bool.self, forKey: .keepAliasOnExecute) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(expansion, forKey: .expansion)
        if keepAliasOnExecute {
            try container.encode(true, forKey: .keepAliasOnExecute)
        }
    }
}

/// YAML 顶层结构
private nonisolated struct AliasFile: Codable {
    var aliases: [CommandAlias]
}

nonisolated final class AliasStore: @unchecked Sendable {
    static let shared = AliasStore()

    private var _aliases: [CommandAlias] = []
    private let dataLock = NSLock()
    var aliases: [CommandAlias] { dataLock.withLock { _aliases } }

    private let fileURL: URL
    private let queue = DispatchQueue(label: "com.runprocess.aliases", qos: .background)

    private init() {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent(AppEnvironment.appSupportFolderName)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("aliases.yml")

        load()

        if aliases.isEmpty {
            dataLock.withLock {
                _aliases = [
                    CommandAlias(name: "gs", expansion: "git status"),
                    CommandAlias(name: "gp", expansion: "git pull --rebase"),
                    CommandAlias(name: "ll", expansion: "ls -lah"),
                    CommandAlias(name: "serve", expansion: "python3 -m http.server 8000"),
                ]
            }
            save()
        }
    }

    // MARK: - 加载

    private func load() {
        if FileManager.default.fileExists(atPath: fileURL.path) {
            loadYAML()
            return
        }
        let legacyURL = fileURL
            .deletingPathExtension()
            .appendingPathExtension("json")
        if FileManager.default.fileExists(atPath: legacyURL.path) {
            loadLegacyJSON(from: legacyURL)
            save()
            try? FileManager.default.removeItem(at: legacyURL)
        }
    }

    private func loadYAML() {
        do {
            let text = try String(contentsOf: fileURL, encoding: .utf8)
            let file = try YAMLDecoder().decode(AliasFile.self, from: text)
            dataLock.withLock { _aliases = file.aliases }
        } catch {
            print("⚠️ Failed to load aliases: \(error)")
            dataLock.withLock { _aliases = [] }
        }
    }

    private func loadLegacyJSON(from url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([CommandAlias].self, from: data)
            dataLock.withLock { _aliases = decoded }
        } catch {
            print("⚠️ Failed to migrate legacy aliases: \(error)")
            dataLock.withLock { _aliases = [] }
        }
    }

    // MARK: - 保存

    private func save() {
        let file = AliasFile(aliases: aliases)
        let url = fileURL
        queue.async {
            do {
                let encoder = YAMLEncoder()
                encoder.options.indent = 2
                var yaml = try encoder.encode(file)

                yaml = yaml.replacingOccurrences(of: "\n- ", with: "\n\n- ")

                let header = """
                # RunProcess aliases
                #
                # 格式:
                #   aliases:
                #     - name: gs
                #       expansion: git status
                #     - name: v
                #       expansion: vim
                #       keepAliasOnExecute: true
                #
                # 修改后重启应用生效。

                """
                try (header + yaml).write(to: url, atomically: true, encoding: .utf8)
            } catch {
                print("⚠️ Failed to save aliases: \(error)")
            }
        }
    }

    // MARK: - 增删查

    func add(_ alias: CommandAlias) {
        dataLock.withLock {
            if let idx = _aliases.firstIndex(where: { $0.name == alias.name }) {
                _aliases[idx] = alias
            } else {
                _aliases.append(alias)
            }
        }
        save()
    }

    func replaceAll(_ aliases: [CommandAlias]) {
        dataLock.withLock { _aliases = aliases }
        save()
    }

    func remove(name: String) {
        dataLock.withLock { _aliases.removeAll { $0.name == name } }
        save()
    }

    func match(prefix: String) -> [CommandAlias] {
        guard !prefix.isEmpty else { return [] }
        return aliases.filter { $0.name.hasPrefix(prefix) }
    }

    func expansion(for name: String) -> String? {
        aliases.first { $0.name == name }?.expansion
    }

    // 👇 新增：自动展开命令里的别名
    func expandAlias(in command: String) -> String {
        expandAliasWithInfo(in: command).command
    }

    /// 展开别名并返回匹配到的别名信息，供界面决定执行时是否保留别名显示。
    func expandAliasWithInfo(in command: String) -> (command: String, alias: CommandAlias?) {
        let parts = command.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = parts.first, !first.isEmpty else { return (command, nil) }
        let name = String(first)
        guard let alias = aliases.first(where: { $0.name == name }) else { return (command, nil) }
        let expanded = parts.count == 1
            ? alias.expansion
            : alias.expansion + " " + parts[1]
        return (expanded, alias)
    }
}
