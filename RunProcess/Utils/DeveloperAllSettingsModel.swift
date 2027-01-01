//
//  DeveloperAllSettingsModel.swift
//  RunProcess
//
//  开发与调试 → 全部设置的编辑状态。
//  低风险项目直接写入；高风险项目先通过系统原生授权。
//

import Foundation
import Combine
internal import AppKit

@MainActor
final class DeveloperAllSettingsModel: ObservableObject {

    @Published var hideOnDeactivate = AppSettings.hideOnDeactivate
    @Published var explainErrors = AppSettings.explainErrors
    @Published var defaultSudo = AppSettings.defaultSudo
    @Published var mainUIMode = AppSettings.mainUIMode
    @Published var sessionModeEnabled = AppSettings.sessionModeEnabled
    @Published var ptyEnabled = AppSettings.ptyEnabled
    @Published var customPathEnabled = AppSettings.customPathEnabled
    @Published var launchAtLogin = LaunchAtLogin.isEnabled
    @Published var hideWindowOnLaunch = AppSettings.hideWindowOnLaunch
    @Published var allowRemoteControl = AppSettings.allowRemoteControl
    @Published var updateChannel = AppSettings.updateChannel
    @Published var remoteDebugLogEnabled = AppSettings.remoteDebugLogEnabled
    @Published var localTimeout = Int(AppSettings.localCommandTimeout)
    @Published var maxOutputMB = AppSettings.maxOutputSizeMB
    @Published var remoteTimeout = Int(AppSettings.remoteCommandTimeout)
    @Published var remoteMaxTimeout = Int(AppSettings.remoteMaxCommandTimeout)

    @Published var defaultWorkingDirectory = AppSettings.defaultWorkingDirectoryRaw
    @Published var shellPath = AppSettings.shellPathRaw
    @Published var customUpdateURL = AppSettings.customUpdateURL

    @Published var feedback: String?
    @Published var feedbackIsError = false

    /// 从 AppSettings 重新读取全部值（其他页面可能修改过设置）。
    func reload() {
        hideOnDeactivate = AppSettings.hideOnDeactivate
        explainErrors = AppSettings.explainErrors
        defaultSudo = AppSettings.defaultSudo
        mainUIMode = AppSettings.mainUIMode
        sessionModeEnabled = AppSettings.sessionModeEnabled
        ptyEnabled = AppSettings.ptyEnabled
        customPathEnabled = AppSettings.customPathEnabled
        launchAtLogin = LaunchAtLogin.isEnabled
        hideWindowOnLaunch = AppSettings.hideWindowOnLaunch
        allowRemoteControl = AppSettings.allowRemoteControl
        updateChannel = AppSettings.updateChannel
        remoteDebugLogEnabled = AppSettings.remoteDebugLogEnabled
        localTimeout = Int(AppSettings.localCommandTimeout)
        maxOutputMB = AppSettings.maxOutputSizeMB
        remoteTimeout = Int(AppSettings.remoteCommandTimeout)
        remoteMaxTimeout = Int(AppSettings.remoteMaxCommandTimeout)
        defaultWorkingDirectory = AppSettings.defaultWorkingDirectoryRaw
        shellPath = AppSettings.shellPathRaw
        customUpdateURL = AppSettings.customUpdateURL
        feedback = nil
        feedbackIsError = false
    }

    // MARK: - 低风险

    func setHideOnDeactivate(_ value: Bool) {
        hideOnDeactivate = value
        AppSettings.hideOnDeactivate = value
    }

    func setExplainErrors(_ value: Bool) {
        explainErrors = value
        AppSettings.explainErrors = value
    }

    func setMainUIMode(_ value: MainUIMode) {
        mainUIMode = value
        AppSettings.mainUIMode = value
    }

    func setSessionModeEnabled(_ value: Bool) {
        sessionModeEnabled = value
        AppSettings.sessionModeEnabled = value
    }

    func setPtyEnabled(_ value: Bool) {
        ptyEnabled = value
        AppSettings.ptyEnabled = value
    }

    func setHideWindowOnLaunch(_ value: Bool) {
        hideWindowOnLaunch = value
        AppSettings.hideWindowOnLaunch = value
    }

    func setRemoteDebugLogEnabled(_ value: Bool) {
        remoteDebugLogEnabled = value
        AppSettings.remoteDebugLogEnabled = value
    }

    func setLocalTimeout(_ seconds: Int) {
        let value = min(max(seconds, 1), 3600)
        localTimeout = value
        AppSettings.localCommandTimeout = TimeInterval(value)
    }

    func setMaxOutputMB(_ megabytes: Int) {
        let value = min(max(megabytes, 1), 100)
        maxOutputMB = value
        AppSettings.maxOutputSizeMB = value
    }

    func setRemoteTimeout(_ seconds: Int) {
        let value = min(max(seconds, 1), 86400)
        remoteTimeout = value
        AppSettings.remoteCommandTimeout = TimeInterval(value)
    }

    func setRemoteMaxTimeout(_ seconds: Int) {
        let value = min(max(seconds, 1), 86400)
        remoteMaxTimeout = value
        AppSettings.remoteMaxCommandTimeout = TimeInterval(value)
    }

    // MARK: - 高风险（需要系统密码授权）

    func setDefaultSudo(_ value: Bool) {
        guard value != defaultSudo else { return }
        guard authorize() else { return }
        defaultSudo = value
        AppSettings.defaultSudo = value
    }

    func setCustomPathEnabled(_ value: Bool) {
        guard value != customPathEnabled else { return }
        guard authorize() else { return }
        customPathEnabled = value
        AppSettings.customPathEnabled = value
    }

    func setAllowRemoteControl(_ value: Bool) {
        guard value != allowRemoteControl else { return }
        guard authorize() else { return }
        allowRemoteControl = value
        AppSettings.allowRemoteControl = value
    }

    func setLaunchAtLogin(_ value: Bool) {
        guard value != launchAtLogin else { return }
        guard authorize() else { return }
        let ok = LaunchAtLogin.setEnabled(value)
        launchAtLogin = LaunchAtLogin.isEnabled
        if !ok {
            feedback = NSLocalizedString("settings.startup.launchAtLogin.error", comment: "")
            feedbackIsError = true
        }
    }

    func setUpdateChannel(_ value: AppSettings.UpdateChannel) {
        guard value != updateChannel else { return }
        guard authorize() else { return }
        updateChannel = value
        AppSettings.updateChannel = value
        (NSApp.delegate as? AppDelegate)?.updateFeedURLPreference()
    }

    func applyShellPath() {
        let expanded = (shellPath as NSString)
            .expandingTildeInPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !expanded.isEmpty, FileManager.default.isExecutableFile(atPath: expanded) else {
            feedback = NSLocalizedString("developer.all.shellInvalid", comment: "")
            feedbackIsError = true
            return
        }
        guard authorize() else { return }
        ShellStore.shared.selectShell(path: expanded)
        shellPath = AppSettings.shellPathRaw
        sessionModeEnabled = AppSettings.sessionModeEnabled
        NotificationCenter.default.post(name: .runProcessShellDidChange, object: nil)
        setApplied()
    }

    func applyCustomUpdateURL() {
        let trimmed = customUpdateURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != AppSettings.customUpdateURL else { return }
        guard authorize() else { return }
        AppSettings.customUpdateURL = trimmed
        customUpdateURL = trimmed
        (NSApp.delegate as? AppDelegate)?.updateFeedURLPreference()
        setApplied()
    }

    // MARK: - 低风险文本

    func applyDefaultWorkingDirectory() {
        let expanded = (defaultWorkingDirectory as NSString)
            .expandingTildeInPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var isDirectory: ObjCBool = false
        if !expanded.isEmpty,
           !FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory)
            || !isDirectory.boolValue {
            feedback = NSLocalizedString("settings.workingDirectory.invalid", comment: "")
            feedbackIsError = true
            return
        }
        AppSettings.defaultWorkingDirectoryRaw = expanded
        defaultWorkingDirectory = AppSettings.defaultWorkingDirectoryRaw
        setApplied()
    }

    // MARK: - 私有

    private func authorize() -> Bool {
        if HighRiskAuthorizer.authorize() {
            return true
        }
        // 用户取消或授权失败：通知 SwiftUI 用模型里的旧值重新渲染控件。
        objectWillChange.send()
        return false
    }

    private func setApplied() {
        feedback = NSLocalizedString("developer.all.applied", comment: "")
        feedbackIsError = false
    }
}
