//
//  Workflow.swift
//  RunProcess
//
//  Created by Haoran on 2026/11/7.
//


import Foundation
import Yams

nonisolated struct Workflow: Codable, Identifiable, Equatable {
    var id: String { name }
    let name: String
    let commands: String
    let description: String

    init(name: String, commands: String, description: String = "") {
        self.name = name
        self.commands = commands
        self.description = description
    }
}

private nonisolated struct WorkflowFile: Codable {
    var workflows: [Workflow]
}

nonisolated final class WorkflowStore: @unchecked Sendable {
    static let shared = WorkflowStore()

    private var _workflows: [Workflow] = []
    private let dataLock = NSLock()
    var workflows: [Workflow] { dataLock.withLock { _workflows } }

    private let fileURL: URL
    private let queue = DispatchQueue(label: "com.runprocess.workflows", qos: .background)

    private init() {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent(AppEnvironment.appSupportFolderName)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("workflows.yml")
        load()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let text = try String(contentsOf: fileURL, encoding: .utf8)
            let file = try YAMLDecoder().decode(WorkflowFile.self, from: text)
            dataLock.withLock { _workflows = file.workflows }
        } catch {
            print("⚠️ Failed to load workflows: \(error)")
            dataLock.withLock { _workflows = [] }
        }
    }

    private func save() {
        let file = WorkflowFile(workflows: workflows)
        let url = fileURL
        queue.async {
            do {
                let encoder = YAMLEncoder()
                encoder.options.indent = 2
                let yaml = try encoder.encode(file)

                let header = """
                # RunProcess workflows
                #
                # 格式:
                #   workflows:
                #     - name: deploy
                #       description: Deploy to production
                #       commands: |
                #         git pull
                #         npm run build
                #
                # 修改后立即生效。

                """
                try (header + yaml).write(to: url, atomically: true, encoding: .utf8)
            } catch {
                print("⚠️ Failed to save workflows: \(error)")
            }
        }
    }

    // MARK: - CRUD

    func add(_ workflow: Workflow) {
        dataLock.withLock {
            if let idx = _workflows.firstIndex(where: { $0.name == workflow.name }) {
                _workflows[idx] = workflow
            } else {
                _workflows.append(workflow)
            }
        }
        save()
    }

    func remove(name: String) {
        dataLock.withLock { _workflows.removeAll { $0.name == name } }
        save()
    }

    func replaceAll(_ newWorkflows: [Workflow]) {
        dataLock.withLock { _workflows = newWorkflows }
        save()
    }

    func match(prefix: String) -> [Workflow] {
        guard !prefix.isEmpty else { return [] }
        return workflows.filter { $0.name.hasPrefix(prefix) }
    }

    func get(name: String) -> Workflow? {
        workflows.first { $0.name == name }
    }

    /// 命令第一个 token 正好是某个工作流名时，返回该工作流。
    func workflow(forCommand command: String) -> Workflow? {
        let first = command.split(separator: " ", maxSplits: 1,
                                  omittingEmptySubsequences: true).first.map(String.init)
        guard let first else { return nil }
        return get(name: first)
    }

    func expandWorkflow(in command: String) -> String {
        let parts = command.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = parts.first, !first.isEmpty else { return command }
        let name = String(first)
        
        guard let workflow = get(name: name) else { return command }
        
        return workflow.commands
    }
}
