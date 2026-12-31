//
//  DeveloperOverviewPane.swift
//  RunProcess
//

import SwiftUI
internal import AppKit

struct DeveloperOverviewPane: View {
    @State private var copied = false

    var body: some View {
        Section {
            ForEach(DeveloperDiagnostics.buildItems()) { item in
                infoRow(item)
            }
        } header: {
            Text(NSLocalizedString("developer.section.build", comment: ""))
        }

        Section {
            ForEach(DeveloperDiagnostics.runtimeItems()) { item in
                infoRow(item)
            }
        } header: {
            Text(NSLocalizedString("developer.section.environment", comment: ""))
        }

        Section {
            Button(NSLocalizedString("developer.action.copyDiagnostics", comment: "")) {
                copyReport()
            }
            Button(NSLocalizedString("developer.action.revealDataFolder", comment: "")) {
                DeveloperPaths.reveal(DeveloperPaths.dataDirectory)
            }
            if copied {
                Text(NSLocalizedString("developer.action.copied", comment: ""))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
        }
    }

    @ViewBuilder
    private func infoRow(_ item: DeveloperInfoItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(item.title)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            Spacer(minLength: 12)
            Text(item.value)
                .font(.system(size: 12, design: .monospaced))
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }

    private func copyReport() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(DeveloperDiagnostics.report(), forType: .string)
        copied = true
    }
}
