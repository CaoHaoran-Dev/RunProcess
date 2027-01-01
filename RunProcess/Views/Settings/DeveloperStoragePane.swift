//
//  DeveloperStoragePane.swift
//  RunProcess
//

import SwiftUI

struct DeveloperStoragePane: View {

    private struct Item: Identifiable {
        let id: String
        let titleKey: String
        let url: URL
    }

    private var items: [Item] {
        [
            Item(id: "data", titleKey: "developer.storage.dataDirectory", url: DeveloperPaths.dataDirectory),
            Item(id: "theme", titleKey: "developer.storage.themeFile", url: DeveloperPaths.themeFile),
            Item(id: "themes", titleKey: "developer.storage.themesFolder", url: DeveloperPaths.themesDirectory),
            Item(id: "audit", titleKey: "developer.storage.auditLog", url: DeveloperPaths.auditLog),
            Item(id: "debugLog", titleKey: "developer.storage.debugLog", url: DeveloperPaths.debugLog),
            Item(id: "traceLog", titleKey: "developer.storage.traceLog", url: DeveloperPaths.developerTraceLog)
        ]
    }

    var body: some View {
        Section {
            ForEach(items) { item in
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(NSLocalizedString(item.titleKey, comment: ""))
                            .font(.system(size: 13))
                        Text((item.url.path as NSString).abbreviatingWithTildeInPath)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 8)
                    Button(NSLocalizedString("developer.action.reveal", comment: "")) {
                        DeveloperPaths.reveal(item.url)
                    }
                    .controlSize(.small)
                }
            }
        } header: {
            Text(NSLocalizedString("developer.category.storage", comment: ""))
        }
    }
}
