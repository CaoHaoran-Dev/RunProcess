//
//  AppSettings.swift
//  RunProcess
//
//  Created by Haoran on 2026/9/13.
//

import Foundation

/// 外观风格
enum AppearanceStyle: String, CaseIterable, Codable {
    case none
    case frostedGlass
    case liquidGlass

    var displayNameKey: String {
        switch self {
        case .none: return "appearance.none"
        case .frostedGlass: return "appearance.frostedGlass"
        case .liquidGlass: return "appearance.liquidGlass"
        }
    }

    var isSupported: Bool {
        switch self {
        case .none, .frostedGlass:
            return true
        case .liquidGlass:
            if #available(macOS 26.0, *) { return true }
            return false
        }
    }
}

/// 主界面风格
enum MainUIMode: String, CaseIterable {
    case classic
    case lite

    var displayNameKey: String {
        switch self {
        case .classic: return "interface.mode.classic"
        case .lite:    return "interface.mode.lite"
        }
    }
}

/// 开发与调试中可独立开启的阶段追踪；只记录处理元数据，不记录命令正文、路径或输出内容。
nonisolated enum DeveloperTraceCategory: String, CaseIterable, Identifiable, Sendable {
    case commandPreprocessing = "developer.trace.commandPreprocessing"
    case suggestions = "developer.trace.suggestions"
    case outputRendering = "developer.trace.outputRendering"
    case errorExplanation = "developer.trace.errorExplanation"

    var id: String { rawValue }
    var titleKey: String { rawValue }
}

/// 全局设置，封装 UserDefaults
enum AppSettings {

    // MARK: - Key Prefix

    private static var keyPrefix: String {
        AppEnvironment.userDefaultsKeyPrefix
    }

    /// 调试页展示当前 UserDefaults key 前缀。
    static var userDefaultsKeyPrefix: String { keyPrefix }

    // MARK: - Update Channel

    enum UpdateChannel: String, CaseIterable {
        case github
        case cloudflare
        case custom

        var displayNameKey: String {
            switch self {
            case .github:     return "updates.channel.github"
            case .cloudflare: return "updates.channel.cloudflare"
            case .custom:     return "updates.channel.custom"
            }
        }
    }

    // MARK: - Keys

    enum Keys {
        static var sessionModeEnabled: String     { keyPrefix + "session.enabled" }
        static var defaultWorkingDirectory: String { keyPrefix + "workingDirectory.default" }
        static var appearanceStyle: String         { keyPrefix + "appearance.style" }
        static var mainUIMode: String              { keyPrefix + "interface.mainUIMode" }
        static var hideOnDeactivate: String        { keyPrefix + "window.hideOnDeactivate" }
        static var defaultSudo: String             { keyPrefix + "sudo.default" }
        static var launchAtLogin: String           { keyPrefix + "startup.launchAtLogin" }
        static var hideWindowOnLaunch: String      { keyPrefix + "startup.hideOnLaunch" }
        static var outputColorsEnabled: String     { keyPrefix + "output.colorsEnabled" }
        static var outputColorScheme: String       { keyPrefix + "output.colorScheme" }
        static var explainErrors: String           { keyPrefix + "output.explainErrors" }

        // 更新源
        static var updateChannel: String           { keyPrefix + "updates.channel" }
        static var customUpdateURL: String         { keyPrefix + "updates.customURL" }
        /// 当前生效的 appcast 地址。不再写进 Sparkle 的 SUFeedURL。
        static var updateFeedURL: String           { keyPrefix + "updates.feedURL" }

        // Shell 与自定义 PATH 注入
        static var shellPath: String               { keyPrefix + "shell.path" }
        static var customPathEnabled: String       { keyPrefix + "paths.customEnabled" }

        // PTY
        static var ptyEnabled: String              { keyPrefix + "pty.enabled" }

        // 远程控制
        static var allowRemoteControl: String      { keyPrefix + "remote.allowControl" }
        static var remoteCommandTimeout: String    { keyPrefix + "remote.commandTimeout" }
        static var remoteMaxCommandTimeout: String { keyPrefix + "remote.maxCommandTimeout" }

        // 开发与调试
        static var localCommandTimeout: String     { keyPrefix + "developer.localCommandTimeout" }
        static var maxOutputSizeMB: String         { keyPrefix + "developer.maxOutputSizeMB" }
        static var remoteDebugLogEnabled: String   { keyPrefix + AppEnvironment.developerRemoteDebugLogKey }
        static var ptyCols: String                 { keyPrefix + AppEnvironment.developerPTYColsKey }
        static var ptyRows: String                 { keyPrefix + AppEnvironment.developerPTYRowsKey }
        static var remoteWebSocketPort: String     { keyPrefix + AppEnvironment.developerRemoteWebSocketPortKey }
        static var remotePairingPort: String       { keyPrefix + AppEnvironment.developerRemotePairingPortKey }
        static var remoteHeartbeatInterval: String { keyPrefix + AppEnvironment.developerRemoteHeartbeatIntervalKey }
        static var remoteHeartbeatTimeout: String  { keyPrefix + AppEnvironment.developerRemoteHeartbeatTimeoutKey }
        static var remoteMaxOutputMB: String       { keyPrefix + AppEnvironment.developerRemoteMaxOutputMBKey }
        static var remoteFileMaxMB: String         { keyPrefix + AppEnvironment.developerRemoteFileMaxMBKey }
        static var traceCommandPreprocessing: String { keyPrefix + DeveloperTraceCategory.commandPreprocessing.rawValue }
        static var traceSuggestions: String        { keyPrefix + DeveloperTraceCategory.suggestions.rawValue }
        static var traceOutputRendering: String    { keyPrefix + DeveloperTraceCategory.outputRendering.rawValue }
        static var traceErrorExplanation: String   { keyPrefix + DeveloperTraceCategory.errorExplanation.rawValue }

        /// 当前渠道下的全部持久化设置 key（用于重置全部设置）。
        static var all: [String] {
            [
                sessionModeEnabled,
                defaultWorkingDirectory,
                appearanceStyle,
                mainUIMode,
                hideOnDeactivate,
                defaultSudo,
                launchAtLogin,
                hideWindowOnLaunch,
                outputColorsEnabled,
                outputColorScheme,
                explainErrors,
                updateChannel,
                customUpdateURL,
                updateFeedURL,
                shellPath,
                shellPath + ".custom",
                customPathEnabled,
                ptyEnabled,
                allowRemoteControl,
                remoteCommandTimeout,
                remoteMaxCommandTimeout,
                localCommandTimeout,
                maxOutputSizeMB,
                remoteDebugLogEnabled,
                ptyCols,
                ptyRows,
                remoteWebSocketPort,
                remotePairingPort,
                remoteHeartbeatInterval,
                remoteHeartbeatTimeout,
                remoteMaxOutputMB,
                remoteFileMaxMB,
                traceCommandPreprocessing,
                traceSuggestions,
                traceOutputRendering,
                traceErrorExplanation
            ]
        }
    }

    private static let defaults = UserDefaults.standard

    // MARK: - 界面模式

    static var mainUIMode: MainUIMode {
        get {
            let raw = defaults.string(forKey: Keys.mainUIMode) ?? ""
            return MainUIMode(rawValue: raw) ?? .classic
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.mainUIMode)
        }
    }

    // MARK: - Shell

    static var shellPathRaw: String {
        get {
            let raw = defaults.string(forKey: Keys.shellPath) ?? ""
            return raw.isEmpty ? "/bin/zsh" : raw
        }
        set { defaults.set(newValue, forKey: Keys.shellPath) }
    }

    static var resolvedShellPath: String {
        let raw = shellPathRaw
        if FileManager.default.isExecutableFile(atPath: raw) {
            return raw
        }
        return "/bin/zsh"
    }

    static var isZshShell: Bool {
        (resolvedShellPath as NSString).lastPathComponent == "zsh"
    }

    // MARK: - 会话模式

    static var sessionModeEnabled: Bool {
        get {
            guard isZshShell else { return false }
            return defaults.bool(forKey: Keys.sessionModeEnabled)
        }
        set { defaults.set(newValue, forKey: Keys.sessionModeEnabled) }
    }

    // MARK: - 默认工作目录

    static var defaultWorkingDirectoryRaw: String {
        get { defaults.string(forKey: Keys.defaultWorkingDirectory) ?? "" }
        set { defaults.set(newValue, forKey: Keys.defaultWorkingDirectory) }
    }

    static var resolvedWorkingDirectory: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let raw = defaultWorkingDirectoryRaw
        guard !raw.isEmpty else { return home }

        let expanded = (raw as NSString).expandingTildeInPath
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory)

        if exists && isDirectory.boolValue {
            return expanded
        } else {
            return home
        }
    }

    static var isWorkingDirectoryValid: Bool {
        let raw = defaultWorkingDirectoryRaw
        guard !raw.isEmpty else { return true }

        let expanded = (raw as NSString).expandingTildeInPath
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory)
        return exists && isDirectory.boolValue
    }

    static var displayWorkingDirectory: String {
        let raw = defaultWorkingDirectoryRaw
        guard !raw.isEmpty else { return "" }
        return (raw as NSString).abbreviatingWithTildeInPath
    }

    // MARK: - 外观风格

    static var appearanceStyleRaw: AppearanceStyle {
        get {
            let raw = defaults.string(forKey: Keys.appearanceStyle) ?? ""
            return AppearanceStyle(rawValue: raw) ?? defaultAppearance
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.appearanceStyle)
        }
    }

    static var resolvedAppearanceStyle: AppearanceStyle {
        let raw = appearanceStyleRaw
        if raw == .liquidGlass && !AppearanceStyle.liquidGlass.isSupported {
            return .frostedGlass
        }
        return raw
    }

    /// 系统默认窗口材质：macOS 26+ 用液态玻璃，旧系统用毛玻璃。
    static var defaultAppearanceStyle: AppearanceStyle {
        defaultAppearanceStyle(for: ProcessInfo.processInfo.operatingSystemVersion)
    }

    /// 按系统版本选择默认材质：macOS Sequoia (15) 及更早版本为毛玻璃，
    /// macOS Tahoe (26) 起才默认液态玻璃。
    static func defaultAppearanceStyle(for version: OperatingSystemVersion) -> AppearanceStyle {
        version.majorVersion >= 26 ? .liquidGlass : .frostedGlass
    }

    private static var defaultAppearance: AppearanceStyle { defaultAppearanceStyle }

    // MARK: - 失焦关闭

    static var hideOnDeactivate: Bool {
        get {
            if defaults.object(forKey: Keys.hideOnDeactivate) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.hideOnDeactivate)
        }
        set { defaults.set(newValue, forKey: Keys.hideOnDeactivate) }
    }

    // MARK: - 默认 Sudo

    static var defaultSudo: Bool {
        get { defaults.bool(forKey: Keys.defaultSudo) }
        set { defaults.set(newValue, forKey: Keys.defaultSudo) }
    }

    // MARK: - 启动

    static var launchAtLogin: Bool {
        get { defaults.bool(forKey: Keys.launchAtLogin) }
        set { defaults.set(newValue, forKey: Keys.launchAtLogin) }
    }

    static var hideWindowOnLaunch: Bool {
        get { defaults.bool(forKey: Keys.hideWindowOnLaunch) }
        set { defaults.set(newValue, forKey: Keys.hideWindowOnLaunch) }
    }

    // MARK: - 输出颜色

    static var outputColorsEnabled: Bool {
        get {
            if defaults.object(forKey: Keys.outputColorsEnabled) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.outputColorsEnabled)
        }
        set { defaults.set(newValue, forKey: Keys.outputColorsEnabled) }
    }

    enum OutputColorScheme: String, CaseIterable, Codable {
        case auto
        case dark
        case light

        var displayNameKey: String {
            switch self {
            case .auto:  return "output.colors.scheme.auto"
            case .dark:  return "output.colors.scheme.dark"
            case .light: return "output.colors.scheme.light"
            }
        }
    }

    static var outputColorScheme: OutputColorScheme {
        get {
            let raw = defaults.string(forKey: Keys.outputColorScheme) ?? ""
            return OutputColorScheme(rawValue: raw) ?? .auto
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.outputColorScheme) }
    }

    // MARK: - 错误解释

    static var explainErrors: Bool {
        get {
            if defaults.object(forKey: Keys.explainErrors) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.explainErrors)
        }
        set { defaults.set(newValue, forKey: Keys.explainErrors) }
    }

    // MARK: - 自定义 PATH 注入

    static var customPathEnabled: Bool {
        get {
            guard isZshShell else { return false }
            if defaults.object(forKey: Keys.customPathEnabled) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.customPathEnabled)
        }
        set { defaults.set(newValue, forKey: Keys.customPathEnabled) }
    }

    // MARK: - 更新源

    static var updateChannel: UpdateChannel {
        get {
            let raw = defaults.string(forKey: Keys.updateChannel) ?? ""
            return UpdateChannel(rawValue: raw) ?? .github
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.updateChannel) }
    }

    static var customUpdateURL: String {
        get { defaults.string(forKey: Keys.customUpdateURL) ?? "" }
        set { defaults.set(newValue, forKey: Keys.customUpdateURL) }
    }

    // MARK: - PTY

    /// 本地命令通过伪终端（PTY）执行。
    static var ptyEnabled: Bool {
        get { defaults.bool(forKey: Keys.ptyEnabled) }
        set { defaults.set(newValue, forKey: Keys.ptyEnabled) }
    }

    /// 由更新渠道推导出的 appcast 地址，通过 SPUUpdaterDelegate 交给 Sparkle；
    /// nil 时 Sparkle 会回退到 Info.plist 里的 SUFeedURL。
    static var updateFeedURL: String? {
        get {
            let raw = defaults.string(forKey: Keys.updateFeedURL) ?? ""
            return raw.isEmpty ? nil : raw
        }
        set {
            if let newValue, !newValue.isEmpty {
                defaults.set(newValue, forKey: Keys.updateFeedURL)
            } else {
                defaults.removeObject(forKey: Keys.updateFeedURL)
            }
        }
    }

    // MARK: - 远程控制

    /// 远程命令默认超时（秒）。本地默认 10 秒对远程编译/部署太短。
    static var remoteCommandTimeout: TimeInterval {
        get {
            let value = defaults.double(forKey: Keys.remoteCommandTimeout)
            return value > 0 ? value : 600
        }
        set {
            defaults.set(newValue, forKey: Keys.remoteCommandTimeout)
        }
    }

    /// 被控端允许远程命令运行的最长时间（秒）。控制端请求再长也会被夹到这里。
    static var remoteMaxCommandTimeout: TimeInterval {
        get {
            let value = defaults.double(forKey: Keys.remoteMaxCommandTimeout)
            return value > 0 ? value : 3600
        }
        set {
            defaults.set(newValue, forKey: Keys.remoteMaxCommandTimeout)
        }
    }

    static var allowRemoteControl: Bool {
        get {
            if defaults.object(forKey: Keys.allowRemoteControl) == nil {
                return false
            }
            return defaults.bool(forKey: Keys.allowRemoteControl)
        }
        set {
            defaults.set(newValue, forKey: Keys.allowRemoteControl)
            if newValue {
                // 配对码通过系统通知送达，权限等用户真正开启远程控制时再要。
                RemotePairingNotifier.requestAuthorizationIfNeeded()
                RemoteServerManager.shared.start()
            } else {
                RemoteServerManager.shared.stop()
            }
        }
    }

    // MARK: - 开发与调试

    /// 本地命令超时（秒），默认 10 秒，范围 5…300。
    static var localCommandTimeout: TimeInterval {
        get {
            let value = defaults.double(forKey: Keys.localCommandTimeout)
            guard value > 0 else { return 10 }
            return min(max(value, 5), 300)
        }
        set {
            defaults.set(min(max(newValue, 5), 300), forKey: Keys.localCommandTimeout)
        }
    }

    /// 输出上限（MB），默认 10 MB，范围 1…50。
    static var maxOutputSizeMB: Int {
        get {
            let value = defaults.integer(forKey: Keys.maxOutputSizeMB)
            guard value > 0 else { return 10 }
            return min(max(value, 1), 50)
        }
        set {
            defaults.set(min(max(newValue, 1), 50), forKey: Keys.maxOutputSizeMB)
        }
    }

    static var maxOutputSizeBytes: Int { maxOutputSizeMB * 1024 * 1024 }

    /// 远程调试日志开关；Debug 构建默认开启，其他构建默认关闭。
    static var remoteDebugLogEnabled: Bool {
        get {
            if defaults.object(forKey: Keys.remoteDebugLogEnabled) == nil {
                return AppEnvironment.isDebug
            }
            return defaults.bool(forKey: Keys.remoteDebugLogEnabled)
        }
        set {
            defaults.set(newValue, forKey: Keys.remoteDebugLogEnabled)
        }
    }

    static func developerTraceEnabled(_ category: DeveloperTraceCategory) -> Bool {
        defaults.bool(forKey: developerTraceKey(category))
    }

    static func setDeveloperTraceEnabled(_ enabled: Bool,
                                         for category: DeveloperTraceCategory) {
        defaults.set(enabled, forKey: developerTraceKey(category))
    }

    private static func developerTraceKey(_ category: DeveloperTraceCategory) -> String {
        switch category {
        case .commandPreprocessing: return Keys.traceCommandPreprocessing
        case .suggestions:          return Keys.traceSuggestions
        case .outputRendering:      return Keys.traceOutputRendering
        case .errorExplanation:     return Keys.traceErrorExplanation
        }
    }

    /// 把开发与调试页的可配置项恢复为默认值。
    static func resetDeveloperSettings() {
        defaults.removeObject(forKey: Keys.localCommandTimeout)
        defaults.removeObject(forKey: Keys.maxOutputSizeMB)
        defaults.removeObject(forKey: Keys.remoteDebugLogEnabled)
        defaults.removeObject(forKey: Keys.ptyCols)
        defaults.removeObject(forKey: Keys.ptyRows)
        defaults.removeObject(forKey: Keys.remoteWebSocketPort)
        defaults.removeObject(forKey: Keys.remotePairingPort)
        defaults.removeObject(forKey: Keys.remoteHeartbeatInterval)
        defaults.removeObject(forKey: Keys.remoteHeartbeatTimeout)
        defaults.removeObject(forKey: Keys.remoteMaxOutputMB)
        defaults.removeObject(forKey: Keys.remoteFileMaxMB)
        defaults.removeObject(forKey: Keys.traceCommandPreprocessing)
        defaults.removeObject(forKey: Keys.traceSuggestions)
        defaults.removeObject(forKey: Keys.traceOutputRendering)
        defaults.removeObject(forKey: Keys.traceErrorExplanation)
    }

    // MARK: - 底层参数

    static func clampedInt(_ key: String, default defaultValue: Int,
                           range: ClosedRange<Int>) -> Int {
        let value = defaults.object(forKey: key) as? NSNumber
        guard let value else { return defaultValue }
        return min(max(value.intValue, range.lowerBound), range.upperBound)
    }

    static func setClampedInt(_ newValue: Int, forKey key: String,
                              range: ClosedRange<Int>) {
        defaults.set(min(max(newValue, range.lowerBound), range.upperBound), forKey: key)
    }

    static var ptyCols: Int {
        get { clampedInt(Keys.ptyCols, default: 80, range: 20...200) }
        set { setClampedInt(newValue, forKey: Keys.ptyCols, range: 20...200) }
    }

    static var ptyRows: Int {
        get { clampedInt(Keys.ptyRows, default: 24, range: 5...80) }
        set { setClampedInt(newValue, forKey: Keys.ptyRows, range: 5...80) }
    }

    static var remoteWebSocketPort: Int {
        get { clampedInt(Keys.remoteWebSocketPort, default: 52731, range: 1024...65535) }
        set { setClampedInt(newValue, forKey: Keys.remoteWebSocketPort, range: 1024...65535) }
    }

    static var remotePairingPort: Int {
        get { clampedInt(Keys.remotePairingPort, default: 52732, range: 1024...65535) }
        set { setClampedInt(newValue, forKey: Keys.remotePairingPort, range: 1024...65535) }
    }

    static var remoteHeartbeatInterval: TimeInterval {
        get { clampedDouble(Keys.remoteHeartbeatInterval, default: 20, range: 5...120) }
        set { setClampedDouble(newValue, forKey: Keys.remoteHeartbeatInterval, range: 5...120) }
    }

    static var remoteHeartbeatTimeout: TimeInterval {
        get { clampedDouble(Keys.remoteHeartbeatTimeout, default: 60, range: 10...180) }
        set { setClampedDouble(newValue, forKey: Keys.remoteHeartbeatTimeout, range: 10...180) }
    }

    static var remoteMaxOutputMB: Int {
        get { clampedInt(Keys.remoteMaxOutputMB, default: 8, range: 1...50) }
        set { setClampedInt(newValue, forKey: Keys.remoteMaxOutputMB, range: 1...50) }
    }

    static var remoteFileMaxMB: Int {
        get { clampedInt(Keys.remoteFileMaxMB, default: 8, range: 1...50) }
        set { setClampedInt(newValue, forKey: Keys.remoteFileMaxMB, range: 1...50) }
    }

    private static func clampedDouble(_ key: String, default defaultValue: Double,
                                      range: ClosedRange<Double>) -> Double {
        guard let value = defaults.object(forKey: key) as? NSNumber else { return defaultValue }
        return min(max(value.doubleValue, range.lowerBound), range.upperBound)
    }

    private static func setClampedDouble(_ newValue: Double, forKey key: String,
                                         range: ClosedRange<Double>) {
        defaults.set(min(max(newValue, range.lowerBound), range.upperBound), forKey: key)
    }

    /// 重置当前渠道下的全部 RunProcess 设置并同步需要立即生效的副作用。
    /// 破坏性操作，调用方必须先通过系统授权。
    static func resetAllSettings() {
        for key in Keys.all {
            defaults.removeObject(forKey: key)
        }
        RemoteServerManager.shared.stop()
        LaunchAtLogin.setEnabled(false)
        NotificationCenter.default.post(name: .runProcessShellDidChange, object: nil)
    }
}
