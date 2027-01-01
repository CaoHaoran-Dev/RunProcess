//
//  DeveloperDangerZonePane.swift
//  RunProcess
//
//  开发与调试 → 高风险操作。每个操作都要通过系统原生授权确认。
//

import SwiftUI
internal import AppKit

struct DeveloperDangerZonePane: View {
    @State private var message: String?

    var body: some View {
        Group {
            Section {
                Text(NSLocalizedString("developer.danger.warning", comment: ""))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                dangerButton("developer.danger.action.history") {
                    CommandHistory.shared.clearAll()
                }
                dangerButton("developer.danger.action.aliases") {
                    AliasStore.shared.replaceAll([])
                }
                dangerButton("developer.danger.action.workflows") {
                    WorkflowStore.shared.replaceAll([])
                }
                dangerButton("developer.danger.action.paths") {
                    PathStore.shared.replaceAll([])
                }
                dangerButton("developer.danger.action.theme") {
                    ThemeStore.shared.resetToDefault()
                }
                dangerButton("developer.danger.action.remoteHosts") {
                    for host in RemoteHostStore.shared.hosts {
                        RemoteHostStore.shared.remove(id: host.id)
                    }
                }
                dangerButton("developer.danger.action.pairedClients") {
                    for client in PairedClientStore.shared.clients {
                        PairedClientStore.shared.remove(id: client.id)
                    }
                }
                dangerButton("developer.danger.action.resetAll") {
                    AppSettings.resetAllSettings()
                    (NSApp.delegate as? AppDelegate)?.updateFeedURLPreference()
                }
            } header: {
                Text(NSLocalizedString("developer.danger.section", comment: ""))
            }

            if let message {
                Section {
                    Text(message)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func dangerButton(_ titleKey: String, action: @escaping () -> Void) -> some View {
        Button(role: .destructive) {
            guard HighRiskAuthorizer.authorize() else { return }
            action()
            let title = NSLocalizedString(titleKey, comment: "")
            message = String(
                format: NSLocalizedString("developer.danger.result", comment: ""),
                title
            )
        } label: {
            Label(NSLocalizedString(titleKey, comment: ""),
                  systemImage: "exclamationmark.triangle")
                .foregroundColor(.red)
        }
    }
}
