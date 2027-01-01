//
//  DeveloperDiagnostics.swift
//  RunProcess
//
//  开发与调试页使用的环境信息与文件位置。
//

import Foundation
internal import AppKit

struct DeveloperInfoItem: Identifiable {
    let id: String
    let title: String
    let value: String
}

enum DeveloperPaths {

    static var dataDirectory: URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent(AppEnvironment.appSupportFolderName, isDirectory: true)
    }

    static var themeFile: URL { ThemeStore.shared.themeFileURL }
    static var themesDirectory: URL { ThemeStore.shared.themesDirectory }
    static var auditLog: URL { RemoteAuditLog.shared.logFileURL }
    static var debugLog: URL { RemoteDebugLog.fileURL }

    /// 未来插件的按渠道隔离存储目录；当前只预留路径，不主动创建。
    static var pluginsDirectory: URL {
        dataDirectory.appendingPathComponent("Plugins", isDirectory: true)
    }

    /// 在 Finder 中显示目录或文件；路径不存在时退回到最近的已存在父目录。
    static func reveal(_ url: URL) {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        if fm.fileExists(atPath: url.path, isDirectory: &isDirectory) {
            if isDirectory.boolValue {
                NSWorkspace.shared.open(url)
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            return
        }
        var parent = url.deletingLastPathComponent()
        while !fm.fileExists(atPath: parent.path) && parent.path != "/" {
            parent = parent.deletingLastPathComponent()
        }
        NSWorkspace.shared.open(parent)
    }
}

enum DeveloperDiagnostics {

    static var channel: String {
        if AppEnvironment.isBeta {
            return NSLocalizedString("developer.channel.beta", comment: "")
        }
        if AppEnvironment.isDebug {
            return NSLocalizedString("developer.channel.debug", comment: "")
        }
        return NSLocalizedString("developer.channel.stable", comment: "")
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    static var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    }

    static var bundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? "—"
    }

    static var osVersion: String {
        ProcessInfo.processInfo.operatingSystemVersionString
    }

    static var architecture: String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "unknown"
        #endif
    }

    private static func onOff(_ value: Bool) -> String {
        value
            ? NSLocalizedString("developer.value.enabled", comment: "")
            : NSLocalizedString("developer.value.disabled", comment: "")
    }

    static func buildItems() -> [DeveloperInfoItem] {
        [
            DeveloperInfoItem(
                id: "channel",
                title: NSLocalizedString("developer.item.channel", comment: ""),
                value: channel),
            DeveloperInfoItem(
                id: "version",
                title: NSLocalizedString("developer.item.version", comment: ""),
                value: appVersion),
            DeveloperInfoItem(
                id: "build",
                title: NSLocalizedString("developer.item.build", comment: ""),
                value: buildNumber),
            DeveloperInfoItem(
                id: "bundle",
                title: NSLocalizedString("developer.item.bundleId", comment: ""),
                value: bundleIdentifier),
            DeveloperInfoItem(
                id: "macos",
                title: NSLocalizedString("developer.item.macos", comment: ""),
                value: osVersion),
            DeveloperInfoItem(
                id: "arch",
                title: NSLocalizedString("developer.item.architecture", comment: ""),
                value: architecture)
        ]
    }

    static func runtimeItems() -> [DeveloperInfoItem] {
        let prefix = AppSettings.userDefaultsKeyPrefix
        return [
            DeveloperInfoItem(
                id: "shell",
                title: NSLocalizedString("developer.item.shell", comment: ""),
                value: AppSettings.resolvedShellPath),
            DeveloperInfoItem(
                id: "pty",
                title: NSLocalizedString("developer.item.pty", comment: ""),
                value: onOff(AppSettings.ptyEnabled)),
            DeveloperInfoItem(
                id: "session",
                title: NSLocalizedString("developer.item.session", comment: ""),
                value: onOff(AppSettings.sessionModeEnabled && AppSettings.isZshShell)),
            DeveloperInfoItem(
                id: "uiMode",
                title: NSLocalizedString("developer.item.uiMode", comment: ""),
                value: NSLocalizedString(AppSettings.mainUIMode.displayNameKey, comment: "")),
            DeveloperInfoItem(
                id: "remote",
                title: NSLocalizedString("developer.item.remote", comment: ""),
                value: onOff(AppSettings.allowRemoteControl)),
            DeveloperInfoItem(
                id: "defaultsPrefix",
                title: NSLocalizedString("developer.item.userDefaultsPrefix", comment: ""),
                value: prefix.isEmpty ? "—" : prefix),
            DeveloperInfoItem(
                id: "keychain",
                title: NSLocalizedString("developer.item.keychainService", comment: ""),
                value: KeychainHelper.shared.serviceName),
            DeveloperInfoItem(
                id: "timeout",
                title: NSLocalizedString("developer.execution.timeout", comment: ""),
                value: String(
                    format: NSLocalizedString("developer.execution.seconds", comment: ""),
                    Int(AppSettings.localCommandTimeout))),
            DeveloperInfoItem(
                id: "maxOutput",
                title: NSLocalizedString("developer.execution.maxOutput", comment: ""),
                value: String(
                    format: NSLocalizedString("developer.execution.megabytes", comment: ""),
                    AppSettings.maxOutputSizeMB)),
            DeveloperInfoItem(
                id: "debugLog",
                title: NSLocalizedString("developer.debugLog.enabled", comment: ""),
                value: onOff(AppSettings.remoteDebugLogEnabled)),
            DeveloperInfoItem(
                id: "pluginRuntime",
                title: NSLocalizedString("developer.plugin.item.runtime", comment: ""),
                value: NSLocalizedString("developer.plugin.runtime.reserved", comment: "")),
            DeveloperInfoItem(
                id: "pluginContract",
                title: NSLocalizedString("developer.plugin.item.contractVersion", comment: ""),
                value: "v\(PluginArchitecture.contractVersion)")
        ]
    }

    static func report() -> String {
        (buildItems() + runtimeItems())
            .map { "\($0.title): \($0.value)" }
            .joined(separator: "\n")
    }
}
