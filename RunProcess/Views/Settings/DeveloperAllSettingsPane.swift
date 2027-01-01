//
//  DeveloperAllSettingsPane.swift
//  RunProcess
//
//  开发与调试 → 全部设置。覆盖全部持久化配置项，高风险项带锁需要系统授权。
//

import SwiftUI

struct DeveloperAllSettingsPane: View {
    @StateObject private var model = DeveloperAllSettingsModel()

    var body: some View {
        Group {
            Section {
                hint(NSLocalizedString("developer.all.requiresAuthHint", comment: ""))
            }

            Section {
                Toggle(isOn: Binding(
                    get: { model.hideOnDeactivate },
                    set: { model.setHideOnDeactivate($0) }
                )) {
                    settingLabel("settings.window.hideOnDeactivate")
                }

                Toggle(isOn: Binding(
                    get: { model.explainErrors },
                    set: { model.setExplainErrors($0) }
                )) {
                    settingLabel("settings.output.explainErrors")
                }

                Toggle(isOn: Binding(
                    get: { model.defaultSudo },
                    set: { model.setDefaultSudo($0) }
                )) {
                    settingLabel("settings.sudo.default", locked: true)
                }

                Picker(selection: Binding(
                    get: { model.mainUIMode },
                    set: { model.setMainUIMode($0) }
                )) {
                    ForEach(MainUIMode.allCases, id: \.self) { mode in
                        Text(NSLocalizedString(mode.displayNameKey, comment: "")).tag(mode)
                    }
                } label: {
                    settingLabel("settings.appearance.uiMode")
                }

                textFieldRow(
                    titleKey: "settings.workingDirectory.title",
                    text: $model.defaultWorkingDirectory,
                    locked: false,
                    apply: model.applyDefaultWorkingDirectory
                )

                textFieldRow(
                    titleKey: "settings.shell.select",
                    text: $model.shellPath,
                    locked: true,
                    apply: model.applyShellPath
                )

                Toggle(isOn: Binding(
                    get: { model.customPathEnabled },
                    set: { model.setCustomPathEnabled($0) }
                )) {
                    settingLabel("settings.paths.injectEnabled", locked: true)
                }
            } header: {
                Text(NSLocalizedString("developer.all.section.general", comment: ""))
            }

            Section {
                Toggle(isOn: Binding(
                    get: { model.sessionModeEnabled },
                    set: { model.setSessionModeEnabled($0) }
                )) {
                    settingLabel("settings.session.enabled")
                }
                .disabled(!AppSettings.isZshShell)

                if !AppSettings.isZshShell {
                    hint(NSLocalizedString("settings.session.requiresZsh", comment: ""))
                }

                Toggle(isOn: Binding(
                    get: { model.ptyEnabled },
                    set: { model.setPtyEnabled($0) }
                )) {
                    settingLabel("settings.pty.enabled")
                }

                valueStepper(
                    titleKey: "developer.execution.timeout",
                    value: model.localTimeout,
                    formatKey: "developer.execution.seconds",
                    range: 1...3600,
                    step: 1,
                    set: model.setLocalTimeout
                )

                valueStepper(
                    titleKey: "developer.execution.maxOutput",
                    value: model.maxOutputMB,
                    formatKey: "developer.execution.megabytes",
                    range: 1...100,
                    step: 1,
                    set: model.setMaxOutputMB
                )
            } header: {
                Text(NSLocalizedString("developer.all.section.session", comment: ""))
            }

            Section {
                Toggle(isOn: Binding(
                    get: { model.allowRemoteControl },
                    set: { model.setAllowRemoteControl($0) }
                )) {
                    settingLabel("settings.remote.allowControl", locked: true)
                }

                Toggle(isOn: Binding(
                    get: { model.remoteDebugLogEnabled },
                    set: { model.setRemoteDebugLogEnabled($0) }
                )) {
                    settingLabel("developer.debugLog.enabled")
                }

                valueStepper(
                    titleKey: "settings.remote.timeout",
                    value: model.remoteTimeout,
                    formatKey: "developer.execution.seconds",
                    range: 1...86400,
                    step: 30,
                    set: model.setRemoteTimeout
                )

                valueStepper(
                    titleKey: "settings.remote.maxTimeout",
                    value: model.remoteMaxTimeout,
                    formatKey: "developer.execution.seconds",
                    range: 1...86400,
                    step: 30,
                    set: model.setRemoteMaxTimeout
                )
            } header: {
                Text(NSLocalizedString("developer.all.section.remote", comment: ""))
            }

            Section {
                Toggle(isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }
                )) {
                    settingLabel("settings.startup.launchAtLogin", locked: true)
                }
                .disabled(!LaunchAtLogin.isSupported)

                Toggle(isOn: Binding(
                    get: { model.hideWindowOnLaunch },
                    set: { model.setHideWindowOnLaunch($0) }
                )) {
                    settingLabel("settings.startup.hideOnLaunch")
                }
            } header: {
                Text(NSLocalizedString("developer.all.section.startup", comment: ""))
            }

            Section {
                Picker(selection: Binding(
                    get: { model.updateChannel },
                    set: { model.setUpdateChannel($0) }
                )) {
                    ForEach(AppSettings.UpdateChannel.allCases, id: \.self) { channel in
                        Text(NSLocalizedString(channel.displayNameKey, comment: "")).tag(channel)
                    }
                } label: {
                    settingLabel("settings.updates.channel", locked: true)
                }

                textFieldRow(
                    titleKey: "developer.all.customUpdateURL",
                    text: $model.customUpdateURL,
                    locked: true,
                    apply: model.applyCustomUpdateURL
                )
            } header: {
                Text(NSLocalizedString("developer.all.section.updates", comment: ""))
            }

            if let feedback = model.feedback {
                Section {
                    Text(feedback)
                        .font(.system(size: 11))
                        .foregroundColor(model.feedbackIsError ? .red : .secondary)
                }
            }
        }
        .onAppear {
            model.reload()
        }
    }

    // MARK: - 控件

    private func settingLabel(_ key: String, locked: Bool = false) -> some View {
        HStack(spacing: 5) {
            Text(NSLocalizedString(key, comment: ""))
            if locked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
        }
    }

    private func textFieldRow(titleKey: String,
                              text: Binding<String>,
                              locked: Bool,
                              apply: @escaping () -> Void) -> some View {
        LabeledContent {
            HStack(spacing: 6) {
                TextField("", text: text)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 180)
                Button(NSLocalizedString("developer.all.apply", comment: "")) {
                    apply()
                }
                .controlSize(.small)
            }
        } label: {
            settingLabel(titleKey, locked: locked)
        }
    }

    private func valueStepper(titleKey: String,
                              value: Int,
                              formatKey: String,
                              range: ClosedRange<Int>,
                              step: Int,
                              set: @escaping (Int) -> Void) -> some View {
        Stepper(
            value: Binding(
                get: { value },
                set: { set($0) }
            ),
            in: range,
            step: step
        ) {
            HStack {
                Text(NSLocalizedString(titleKey, comment: ""))
                Spacer()
                Text(String(format: NSLocalizedString(formatKey, comment: ""), value))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.secondary)
            }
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
