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
                DeveloperParameterSlider(
                    titleKey: "developer.execution.timeout",
                    value: $timeoutSeconds,
                    formatKey: "developer.execution.seconds",
                    range: 1...3600,
                    step: 1
                )
                .onChange(of: timeoutSeconds) { seconds in
                    AppSettings.localCommandTimeout = TimeInterval(seconds)
                    resetMessage = nil
                }
                hint(NSLocalizedString("developer.execution.timeout.hint", comment: ""))
            } header: {
                Text(NSLocalizedString("developer.section.execution", comment: ""))
            }

            Section {
                DeveloperParameterSlider(
                    titleKey: "developer.execution.maxOutput",
                    value: $maxOutputMB,
                    formatKey: "developer.execution.megabytes",
                    range: 1...100,
                    step: 1
                )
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
