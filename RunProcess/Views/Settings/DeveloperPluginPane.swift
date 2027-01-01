//
//  DeveloperPluginPane.swift
//  RunProcess
//
//  开发与调试 → 插件：展示未来插件系统的契约、扩展点与存储边界。
//  本页不提供插件安装、启用或执行入口。
//

import SwiftUI

struct DeveloperPluginPane: View {

    var body: some View {
        Group {
            Section {
                statusRow(
                    titleKey: "developer.plugin.item.runtime",
                    value: NSLocalizedString("developer.plugin.runtime.reserved", comment: "")
                )
                statusRow(
                    titleKey: "developer.plugin.item.contractVersion",
                    value: "v\(PluginArchitecture.contractVersion)"
                )
                hint(NSLocalizedString("developer.plugin.architecture.hint", comment: ""))
            } header: {
                Text(NSLocalizedString("developer.plugin.section.architecture", comment: ""))
            }

            Section {
                ForEach(PluginExtensionPoint.allCases) { point in
                    extensionRow(point)
                }
                hint(NSLocalizedString("developer.plugin.extension.hint", comment: ""))
            } header: {
                Text(NSLocalizedString("developer.plugin.section.extensions", comment: ""))
            }

            Section {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(NSLocalizedString("developer.plugin.storage.directory", comment: ""))
                            .font(.system(size: 13))
                        Text((DeveloperPaths.pluginsDirectory.path as NSString).abbreviatingWithTildeInPath)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 8)
                    Button(NSLocalizedString("developer.action.reveal", comment: "")) {
                        DeveloperPaths.reveal(DeveloperPaths.pluginsDirectory)
                    }
                    .controlSize(.small)
                }
                hint(NSLocalizedString("developer.plugin.storage.hint", comment: ""))
            } header: {
                Text(NSLocalizedString("developer.plugin.section.storage", comment: ""))
            }
        }
    }

    private func statusRow(titleKey: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(NSLocalizedString(titleKey, comment: ""))
                .font(.system(size: 13))
            Spacer(minLength: 12)
            Text(value)
                .font(.system(size: 12, design: .monospaced))
                .multilineTextAlignment(.trailing)
        }
    }

    private func extensionRow(_ point: PluginExtensionPoint) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(NSLocalizedString(point.titleKey, comment: ""))
                    .font(.system(size: 13))
                Text(NSLocalizedString(point.summaryKey, comment: ""))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(point.rawValue)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 8)
            Text(NSLocalizedString("developer.plugin.extension.reserved", comment: ""))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.secondary.opacity(0.12)))
        }
    }

    @ViewBuilder
    private func hint(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 11))
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
