//
//  DeveloperRawEditors.swift
//  RunProcess
//
//  底层配置：原始 UserDefaults（JSON）编辑器与数据文件（YAML）编辑器。
//  保存前统一通过系统原生授权。
//

import SwiftUI
import Foundation
import Yams

// MARK: - 原始 UserDefaults

struct RawPreferencesEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var feedback: String?
    @State private var feedbackIsError = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(NSLocalizedString("developer.raw.defaults.title", comment: ""))
                .font(.system(size: 16, weight: .semibold))
            Text(NSLocalizedString("developer.raw.defaults.hint", comment: ""))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            TextEditor(text: $text)
                .font(.system(size: 12, design: .monospaced))
                .frame(minWidth: 620, minHeight: 380)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                )

            if let feedback {
                Text(feedback)
                    .font(.system(size: 11))
                    .foregroundColor(feedbackIsError ? .red : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button(NSLocalizedString("developer.raw.editor.reload", comment: "")) {
                    load()
                }
                Spacer()
                Button(NSLocalizedString("developer.raw.editor.cancel", comment: "")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button(NSLocalizedString("developer.raw.editor.save", comment: "")) {
                    save()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .onAppear {
            load()
        }
    }

    private func load() {
        let prefix = AppEnvironment.userDefaultsKeyPrefix
        var payload: [String: Any] = [:]
        for (key, value) in UserDefaults.standard.dictionaryRepresentation() where key.hasPrefix(prefix) {
            payload[String(key.dropFirst(prefix.count))] = sanitize(value)
        }
        if JSONSerialization.isValidJSONObject(payload),
           let data = try? JSONSerialization.data(
               withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
           let string = String(data: data, encoding: .utf8) {
            text = string
            feedback = nil
            feedbackIsError = false
        } else {
            text = "{}"
            feedback = NSLocalizedString("developer.raw.defaults.loadFailed", comment: "")
            feedbackIsError = true
        }
    }

    private func sanitize(_ value: Any) -> Any {
        if value is String || value is NSNumber || value is [Any] || value is [String: Any] {
            return value
        }
        return String(describing: value)
    }

    private func save() {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dictionary = object as? [String: Any] else {
            feedback = NSLocalizedString("developer.raw.defaults.invalid", comment: "")
            feedbackIsError = true
            return
        }
        guard HighRiskAuthorizer.authorize() else { return }

        let prefix = AppEnvironment.userDefaultsKeyPrefix
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
            defaults.removeObject(forKey: key)
        }
        for (key, value) in dictionary {
            guard !key.isEmpty, !(value is NSNull) else { continue }
            let fullKey = key.hasPrefix(prefix) ? key : prefix + key
            defaults.set(value, forKey: fullKey)
        }
        feedback = NSLocalizedString("developer.raw.defaults.saved", comment: "")
        feedbackIsError = false
    }
}

// MARK: - 数据文件

struct RawDataFileEditorView: View {
    private struct DataFile: Identifiable {
        let id: String
        let name: String
        let url: URL
    }

    private let files: [DataFile] = [
        DataFile(id: "history", name: "history.yml",
                 url: DeveloperPaths.dataDirectory.appendingPathComponent("history.yml")),
        DataFile(id: "aliases", name: "aliases.yml",
                 url: DeveloperPaths.dataDirectory.appendingPathComponent("aliases.yml")),
        DataFile(id: "workflows", name: "workflows.yml",
                 url: DeveloperPaths.dataDirectory.appendingPathComponent("workflows.yml")),
        DataFile(id: "paths", name: "paths.yml",
                 url: DeveloperPaths.dataDirectory.appendingPathComponent("paths.yml")),
        DataFile(id: "hosts", name: "remote_hosts.yml",
                 url: DeveloperPaths.dataDirectory.appendingPathComponent("remote_hosts.yml")),
        DataFile(id: "clients", name: "paired_clients.yml",
                 url: DeveloperPaths.dataDirectory.appendingPathComponent("paired_clients.yml")),
        DataFile(id: "policy", name: "remote_access.yml",
                 url: DeveloperPaths.dataDirectory.appendingPathComponent("remote_access.yml")),
        DataFile(id: "theme", name: "theme.yml", url: DeveloperPaths.themeFile)
    ]

    @Environment(\.dismiss) private var dismiss
    @State private var selectedID = "history"
    @State private var text = ""
    @State private var feedback: String?
    @State private var feedbackIsError = false

    private var selectedFile: DataFile {
        files.first(where: { $0.id == selectedID }) ?? files[0]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(NSLocalizedString("developer.raw.files.title", comment: ""))
                .font(.system(size: 16, weight: .semibold))
            Text(NSLocalizedString("developer.raw.files.hint", comment: ""))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Picker(NSLocalizedString("developer.raw.files.file", comment: ""), selection: $selectedID) {
                ForEach(files) { file in
                    Text(file.name).tag(file.id)
                }
            }
            .onChange(of: selectedID) { _ in
                load()
            }

            TextEditor(text: $text)
                .font(.system(size: 12, design: .monospaced))
                .frame(minWidth: 620, minHeight: 360)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                )

            if let feedback {
                Text(feedback)
                    .font(.system(size: 11))
                    .foregroundColor(feedbackIsError ? .red : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button(NSLocalizedString("developer.raw.editor.reload", comment: "")) {
                    load()
                }
                Spacer()
                Button(NSLocalizedString("developer.raw.editor.cancel", comment: "")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button(NSLocalizedString("developer.raw.editor.save", comment: "")) {
                    save()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .onAppear {
            load()
        }
    }

    private func load() {
        text = (try? String(contentsOf: selectedFile.url, encoding: .utf8)) ?? ""
        feedback = nil
        feedbackIsError = false
    }

    private func save() {
        do {
            _ = try Yams.load(yaml: text)
        } catch {
            feedback = NSLocalizedString("developer.raw.files.invalid", comment: "")
            feedbackIsError = true
            return
        }
        guard HighRiskAuthorizer.authorize() else { return }
        do {
            let url = selectedFile.url
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            feedback = error.localizedDescription
            feedbackIsError = true
            return
        }
        feedback = NSLocalizedString("developer.raw.files.saved", comment: "")
        feedbackIsError = false
    }
}
