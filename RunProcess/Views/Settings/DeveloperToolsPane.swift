//
//  DeveloperToolsPane.swift
//  RunProcess
//

import SwiftUI
import Foundation

struct DeveloperToolsPane: View {
    @State private var themeMessage: String?
    @State private var remoteMessage: String?
    @State private var debugLogMessage: String?
    @State private var remoteRunning = RemoteServerManager.shared.isRunning
    @State private var debugLogExists = FileManager.default.fileExists(atPath: DeveloperPaths.debugLog.path)
    @State private var debugLogEnabled = AppSettings.remoteDebugLogEnabled
    @State private var traceLogExists = FileManager.default.fileExists(
        atPath: DeveloperPaths.developerTraceLog.path)

    private var remoteEnabled: Bool { AppSettings.allowRemoteControl }

    var body: some View {
        Group {
            Section {
                Button(NSLocalizedString("developer.action.reloadTheme", comment: "")) {
                    reloadTheme()
                }
                feedback(themeMessage)
            } header: {
                Text(NSLocalizedString("developer.section.theme", comment: ""))
            }

            Section {
                HStack {
                    Text(NSLocalizedString("developer.remote.status", comment: ""))
                        .font(.system(size: 13))
                    Spacer()
                    Text(remoteStatusText)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                Button(NSLocalizedString("developer.action.restartRemote", comment: "")) {
                    restartRemoteServer()
                }
                .disabled(!remoteEnabled)
                if !remoteEnabled {
                    hint(NSLocalizedString("developer.restartRemote.disabled", comment: ""))
                }
                feedback(remoteMessage)
            } header: {
                Text(NSLocalizedString("developer.section.remote", comment: ""))
            }

            Section {
                Toggle(NSLocalizedString("developer.debugLog.enabled", comment: ""), isOn: $debugLogEnabled)
                    .font(.system(size: 13))
                    .onChange(of: debugLogEnabled) { enabled in
                        AppSettings.remoteDebugLogEnabled = enabled
                        debugLogExists = FileManager.default.fileExists(atPath: DeveloperPaths.debugLog.path)
                    }
                hint(NSLocalizedString("developer.debugLog.hint", comment: ""))
                Button(NSLocalizedString("developer.action.revealDebugLog", comment: "")) {
                    DeveloperPaths.reveal(DeveloperPaths.debugLog)
                }
                .disabled(!debugLogExists)
                Button(NSLocalizedString("developer.action.clearDebugLog", comment: "")) {
                    clearDebugLog()
                }
                .disabled(!debugLogExists)
                if !debugLogExists {
                    hint(NSLocalizedString("developer.debugLog.missing", comment: ""))
                }
                feedback(debugLogMessage)
            } header: {
                Text(NSLocalizedString("developer.section.debugLog", comment: ""))
            }

            Section {
                ForEach(DeveloperTraceCategory.allCases) { category in
                    Toggle(NSLocalizedString(category.titleKey, comment: ""), isOn: traceBinding(category))
                        .font(.system(size: 13))
                }
                hint(NSLocalizedString("developer.trace.hint", comment: ""))
                Button(NSLocalizedString("developer.trace.revealLog", comment: "")) {
                    DeveloperPaths.reveal(DeveloperPaths.developerTraceLog)
                }
                .disabled(!traceLogExists)
                Button(NSLocalizedString("developer.trace.clearLog", comment: "")) {
                    DeveloperTraceLog.reset()
                    traceLogExists = FileManager.default.fileExists(
                        atPath: DeveloperPaths.developerTraceLog.path)
                }
                .disabled(!traceLogExists)
                if !traceLogExists {
                    hint(NSLocalizedString("developer.trace.logMissing", comment: ""))
                }
            } header: {
                Text(NSLocalizedString("developer.trace.section", comment: ""))
            }
        }
        .onAppear {
            refreshState()
        }
    }

    private var remoteStatusText: String {
        if remoteRunning {
            return String(
                format: NSLocalizedString("developer.remote.running", comment: ""),
                Int(RemoteServerManager.webSocketPort),
                Int(RemoteServerManager.pairingPort)
            )
        }
        return NSLocalizedString("developer.remote.stopped", comment: "")
    }

    private func refreshState() {
        remoteRunning = RemoteServerManager.shared.isRunning
        debugLogExists = FileManager.default.fileExists(atPath: DeveloperPaths.debugLog.path)
        debugLogEnabled = AppSettings.remoteDebugLogEnabled
        traceLogExists = FileManager.default.fileExists(atPath: DeveloperPaths.developerTraceLog.path)
    }

    private func reloadTheme() {
        if ThemeStore.shared.reloadFromDisk() {
            themeMessage = NSLocalizedString("developer.reloadTheme.success", comment: "")
        } else {
            themeMessage = NSLocalizedString("developer.reloadTheme.failure", comment: "")
        }
    }

    private func restartRemoteServer() {
        guard AppSettings.allowRemoteControl else { return }
        RemoteServerManager.shared.stop()
        RemoteServerManager.shared.start()
        remoteRunning = RemoteServerManager.shared.isRunning
        if remoteRunning {
            remoteMessage = String(
                format: NSLocalizedString("developer.restartRemote.success", comment: ""),
                Int(RemoteServerManager.webSocketPort)
            )
        } else {
            remoteMessage = NSLocalizedString("developer.restartRemote.failure", comment: "")
        }
    }

    private func clearDebugLog() {
        RemoteDebugLog.reset()
        debugLogExists = FileManager.default.fileExists(atPath: DeveloperPaths.debugLog.path)
        debugLogMessage = NSLocalizedString("developer.debugLog.cleared", comment: "")
    }

    private func traceBinding(_ category: DeveloperTraceCategory) -> Binding<Bool> {
        Binding(
            get: { AppSettings.developerTraceEnabled(category) },
            set: { AppSettings.setDeveloperTraceEnabled($0, for: category) }
        )
    }

    @ViewBuilder
    private func feedback(_ message: String?) -> some View {
        if let message {
            Text(message)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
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
