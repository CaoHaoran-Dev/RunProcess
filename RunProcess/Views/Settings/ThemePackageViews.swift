//
//  ThemePackageViews.swift
//  RunProcess
//
//  主题属性与 .rtp 主题包导出高级选项。
//

import SwiftUI

struct ThemeMetadataFields: View {
    @Binding var info: ThemePackageInfo
    var isReadOnly: Bool

    var body: some View {
        Group {
            LabeledContent(NSLocalizedString("theme.export.name", comment: "")) {
                Text(info.name ?? "")
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
            }
            TextField(NSLocalizedString("theme.export.author", comment: ""), text: binding(\.author))
            TextField(NSLocalizedString("theme.export.version", comment: ""), text: binding(\.version))
            TextField(NSLocalizedString("theme.export.homepage", comment: ""), text: binding(\.homepage))
            TextField(NSLocalizedString("theme.export.license", comment: ""), text: binding(\.license))
            VStack(alignment: .leading, spacing: 4) {
                Text(NSLocalizedString("theme.export.description", comment: ""))
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                TextEditor(text: binding(\.description))
                    .font(.system(size: 12))
                    .frame(minHeight: 64)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(Color.primary.opacity(0.15), lineWidth: 1)
                    )
            }
        }
        .disabled(isReadOnly)
    }

    private func binding(_ keyPath: WritableKeyPath<ThemePackageInfo, String?>) -> Binding<String> {
        Binding(
            get: { info[keyPath: keyPath] ?? "" },
            set: { info[keyPath: keyPath] = $0.isEmpty ? nil : $0 }
        )
    }
}

struct ThemePropertiesSheet: View {
    let isReadOnly: Bool
    let onSave: (ThemePackageInfo) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var info: ThemePackageInfo
    @State private var errorMessage: String?

    init(initialInfo: ThemePackageInfo,
         isReadOnly: Bool,
         onSave: @escaping (ThemePackageInfo) throws -> Void) {
        self.isReadOnly = isReadOnly
        self.onSave = onSave
        _info = State(initialValue: initialInfo)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(NSLocalizedString("theme.properties.title", comment: ""))
                .font(.system(size: 16, weight: .semibold))
                .padding(.horizontal, 20)
                .padding(.top, 20)

            Form {
                Section {
                    ThemeMetadataFields(info: $info, isReadOnly: isReadOnly)
                } footer: {
                    if isReadOnly {
                        Text(NSLocalizedString("theme.properties.builtin.footer", comment: ""))
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                }
            }
            .formStyle(.grouped)

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 11))
                    .foregroundColor(.red)
                    .padding(.horizontal, 20)
            }

            HStack {
                Spacer()
                Button(NSLocalizedString(
                    isReadOnly ? "theme.properties.close" : "button.cancel",
                    comment: ""
                )) {
                    dismiss()
                }
                if !isReadOnly {
                    Button(NSLocalizedString("button.save", comment: "")) {
                        do {
                            try onSave(info)
                            dismiss()
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .frame(width: 460, height: 430)
    }
}

struct ThemeExportRequest: Identifiable {
    let id = UUID()
    let presetID: String?
    let themeName: String
    let info: ThemePackageInfo
}

struct ThemeExportSheet: View {
    let request: ThemeExportRequest
    let onExport: (Bool, ThemePackageInfo) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var info: ThemePackageInfo
    @State private var includeInfo: Bool = true
    @State private var showAdvanced: Bool = true

    init(request: ThemeExportRequest, onExport: @escaping (Bool, ThemePackageInfo) -> Void) {
        self.request = request
        self.onExport = onExport
        _info = State(initialValue: request.info)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(NSLocalizedString("theme.export.title", comment: ""))
                .font(.system(size: 16, weight: .semibold))
                .padding(.horizontal, 20)
                .padding(.top, 20)
            Text(NSLocalizedString("theme.export.formatNote", comment: ""))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .padding(.horizontal, 20)

            Form {
                Section {
                    LabeledContent(NSLocalizedString("theme.export.name", comment: "")) {
                        Text(request.themeName)
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                    }
                }
                Section {
                    DisclosureGroup(
                        NSLocalizedString("theme.export.advanced", comment: ""),
                        isExpanded: $showAdvanced
                    ) {
                        Toggle(NSLocalizedString("theme.export.includeInfo", comment: ""),
                               isOn: $includeInfo)
                        Text(NSLocalizedString("theme.export.includeInfo.footer", comment: ""))
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        ThemeMetadataFields(info: $info, isReadOnly: !includeInfo)
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button(NSLocalizedString("button.cancel", comment: "")) { dismiss() }
                Button(NSLocalizedString("theme.export.action", comment: "")) {
                    onExport(includeInfo, info)
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .frame(width: 500, height: 500)
    }
}
