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

    init(name: String, expansion: String) {
        self.name = name
        self.expansion = expansion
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
            print("⚠️ 加载别名失败: \(error)")
            dataLock.withLock { _aliases = [] }
        }
    }

    private func loadLegacyJSON(from url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([CommandAlias].self, from: data)
            dataLock.withLock { _aliases = decoded }
        } catch {
            print("⚠️ 迁移旧别名失败: \(error)")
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
                #
                # 修改后重启应用生效。

                """
                try (header + yaml).write(to: url, atomically: true, encoding: .utf8)
            } catch {
                print("⚠️ 保存别名失败: \(error)")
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
        let parts = command.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = parts.first, !first.isEmpty else { return command }
        let name = String(first)
        guard let expansion = expansion(for: name) else { return command }
        if parts.count == 1 { return expansion }
        return expansion + " " + parts[1]
    }
}
