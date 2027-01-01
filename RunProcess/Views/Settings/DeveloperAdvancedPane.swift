//
//  DeveloperAdvancedPane.swift
//  RunProcess
//
//  开发与调试 → 底层配置：普通设置页不暴露的 PTY / 远程协议参数，
//  以及原始 UserDefaults 与数据文件编辑器入口。
//

import SwiftUI
import Foundation

struct DeveloperAdvancedPane: View {
    @State private var ptyCols = AppSettings.ptyCols
    @State private var ptyRows = AppSettings.ptyRows
    @State private var heartbeatInterval = Int(AppSettings.remoteHeartbeatInterval)
    @State private var heartbeatTimeout = Int(AppSettings.remoteHeartbeatTimeout)
    @State private var remoteMaxOutputMB = AppSettings.remoteMaxOutputMB
    @State private var remoteFileMaxMB = AppSettings.remoteFileMaxMB
    @State private var webSocketPortText = String(AppSettings.remoteWebSocketPort)
    @State private var pairingPortText = String(AppSettings.remotePairingPort)
    @State private var feedback: String?
    @State private var feedbackIsError = false
    @State private var showRawPreferences = false
    @State private var showDataFileEditor = false

    var body: some View {
        Group {
            Section {
                hint(NSLocalizedString("developer.advanced.hint", comment: ""))
            }

            Section {
                DeveloperParameterSlider(
                    titleKey: "developer.advanced.ptyCols",
                    value: $ptyCols,
                    range: 20...300,
                    step: 1
                ) { newValue in
                    AppSettings.ptyCols = newValue
                }
                DeveloperParameterSlider(
                    titleKey: "developer.advanced.ptyRows",
                    value: $ptyRows,
                    range: 5...100,
                    step: 1
                ) { newValue in
                    AppSettings.ptyRows = newValue
                }
            } header: {
                Text(NSLocalizedString("developer.advanced.section.pty", comment: ""))
            }

            Section {
                portRow(titleKey: "developer.advanced.websocketPort", text: $webSocketPortText)
                portRow(titleKey: "developer.advanced.pairingPort", text: $pairingPortText)
                Button(NSLocalizedString("developer.all.apply", comment: "")) {
                    applyPorts()
                }
                .controlSize(.small)

                DeveloperParameterSlider(
                    titleKey: "developer.advanced.heartbeatInterval",
                    value: $heartbeatInterval,
                    formatKey: "developer.execution.seconds",
                    range: 5...300,
                    step: 5
                ) { newValue in
                    AppSettings.remoteHeartbeatInterval = TimeInterval(newValue)
                }
                DeveloperParameterSlider(
                    titleKey: "developer.advanced.heartbeatTimeout",
                    value: $heartbeatTimeout,
                    formatKey: "developer.execution.seconds",
                    range: 10...600,
                    step: 10
                ) { newValue in
                    AppSettings.remoteHeartbeatTimeout = TimeInterval(newValue)
                }
                DeveloperParameterSlider(
                    titleKey: "developer.advanced.remoteMaxOutput",
                    value: $remoteMaxOutputMB,
                    formatKey: "developer.execution.megabytes",
                    range: 1...100,
                    step: 1
                ) { newValue in
                    AppSettings.remoteMaxOutputMB = newValue
                }
                DeveloperParameterSlider(
                    titleKey: "developer.advanced.remoteFileMax",
                    value: $remoteFileMaxMB,
                    formatKey: "developer.execution.megabytes",
                    range: 1...100,
                    step: 1
                ) { newValue in
                    AppSettings.remoteFileMaxMB = newValue
                }
                hint(NSLocalizedString("developer.advanced.remoteHint", comment: ""))
            } header: {
                Text(NSLocalizedString("developer.advanced.section.remote", comment: ""))
            }

            Section {
                Button(NSLocalizedString("developer.advanced.rawDefaults", comment: "")) {
                    showRawPreferences = true
                }
                hint(NSLocalizedString("developer.advanced.rawDefaultsHint", comment: ""))

                Button(NSLocalizedString("developer.advanced.rawFiles", comment: "")) {
                    showDataFileEditor = true
                }
                hint(NSLocalizedString("developer.advanced.rawFilesHint", comment: ""))
            } header: {
                Text(NSLocalizedString("developer.advanced.section.raw", comment: ""))
            }

            if let feedback {
                Section {
                    Text(feedback)
                        .font(.system(size: 11))
                        .foregroundColor(feedbackIsError ? .red : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onAppear {
            syncFromSettings()
        }
        .sheet(isPresented: $showRawPreferences) {
            RawPreferencesEditorView()
        }
        .sheet(isPresented: $showDataFileEditor) {
            RawDataFileEditorView()
        }
    }

    // MARK: - 控件

    private func portRow(titleKey: String, text: Binding<String>) -> some View {
        HStack {
            Text(NSLocalizedString(titleKey, comment: ""))
            Spacer()
            TextField("", text: text)
                .textFieldStyle(.roundedBorder)
                .frame(width: 90)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 12, design: .monospaced))
        }
    }

    private func applyPorts() {
        guard let wsPort = Int(webSocketPortText.trimmingCharacters(in: .whitespaces)),
              let pairingPort = Int(pairingPortText.trimmingCharacters(in: .whitespaces)),
              (1024...65535).contains(wsPort),
              (1024...65535).contains(pairingPort),
              wsPort != pairingPort else {
            feedback = NSLocalizedString("developer.advanced.portInvalid", comment: "")
            feedbackIsError = true
            return
        }
        AppSettings.remoteWebSocketPort = wsPort
        AppSettings.remotePairingPort = pairingPort
        RemoteServerManager.webSocketPort = UInt16(wsPort)
        RemoteServerManager.pairingPort = UInt16(pairingPort)
        webSocketPortText = String(AppSettings.remoteWebSocketPort)
        pairingPortText = String(AppSettings.remotePairingPort)
        feedback = NSLocalizedString("developer.advanced.portApplied", comment: "")
        feedbackIsError = false
    }

    private func syncFromSettings() {
        ptyCols = AppSettings.ptyCols
        ptyRows = AppSettings.ptyRows
        heartbeatInterval = Int(AppSettings.remoteHeartbeatInterval)
        heartbeatTimeout = Int(AppSettings.remoteHeartbeatTimeout)
        remoteMaxOutputMB = AppSettings.remoteMaxOutputMB
        remoteFileMaxMB = AppSettings.remoteFileMaxMB
        webSocketPortText = String(AppSettings.remoteWebSocketPort)
        pairingPortText = String(AppSettings.remotePairingPort)
        feedback = nil
        feedbackIsError = false
    }

    @ViewBuilder
    private func hint(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 11))
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
