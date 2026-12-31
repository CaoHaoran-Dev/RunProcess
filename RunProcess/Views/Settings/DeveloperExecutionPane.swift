//
//  DeveloperExecutionPane.swift
//  RunProcess
//

import SwiftUI

struct DeveloperExecutionPane: View {
    @State private var timeoutSeconds = Int(AppSettings.localCommandTimeout)
    @State private var maxOutputMB = AppSettings.maxOutputSizeMB
    @State private var resetMessage: String?

    var body: some View {
        Group {
            Section {
                Stepper(value: $timeoutSeconds, in: 1...3600) {
                    LabeledContent(NSLocalizedString("developer.execution.timeout", comment: "")) {
                        Text(String(
                            format: NSLocalizedString("developer.execution.seconds", comment: ""),
                            timeoutSeconds))
                            .font(.system(size: 12, design: .monospaced))
                    }
                }
                .onChange(of: timeoutSeconds) { seconds in
                    AppSettings.localCommandTimeout = TimeInterval(seconds)
                    resetMessage = nil
                }
                hint(NSLocalizedString("developer.execution.timeout.hint", comment: ""))
            } header: {
                Text(NSLocalizedString("developer.section.execution", comment: ""))
            }

            Section {
                Stepper(value: $maxOutputMB, in: 1...100) {
                    LabeledContent(NSLocalizedString("developer.execution.maxOutput", comment: "")) {
                        Text(String(
                            format: NSLocalizedString("developer.execution.megabytes", comment: ""),
                            maxOutputMB))
                            .font(.system(size: 12, design: .monospaced))
                    }
                }
                .onChange(of: maxOutputMB) { megabytes in
                    AppSettings.maxOutputSizeMB = megabytes
                    resetMessage = nil
                }
                hint(NSLocalizedString("developer.execution.output.hint", comment: ""))
            } header: {
                Text(NSLocalizedString("developer.section.output", comment: ""))
            }

            Section {
                Button(NSLocalizedString("developer.action.resetExecutionDefaults", comment: "")) {
                    resetDefaults()
                }
                if let resetMessage {
                    Text(resetMessage)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }
        }
        .onAppear {
            timeoutSeconds = Int(AppSettings.localCommandTimeout)
            maxOutputMB = AppSettings.maxOutputSizeMB
        }
    }

    private func resetDefaults() {
        AppSettings.resetDeveloperSettings()
        timeoutSeconds = Int(AppSettings.localCommandTimeout)
        maxOutputMB = AppSettings.maxOutputSizeMB
        resetMessage = NSLocalizedString("developer.execution.reset.done", comment: "")
    }

    @ViewBuilder
    private func hint(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 11))
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
