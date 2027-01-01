//
//  PluginContracts.swift
//  RunProcess
//
//  未来 JS/TS 插件系统的稳定契约。
//  当前只保留清单、权限、扩展点与 API 边界，不包含加载、安装或执行逻辑。
//

import Foundation

nonisolated enum PluginArchitecture {
    /// 清单字段、权限与扩展点标识的兼容版本；破坏性调整必须递增。
    static let contractVersion = 2

    /// 未来插件清单在插件目录中使用的文件名。
    static let manifestFilename = "plugin.yml"

    /// 插件使用 JavaScript / TypeScript；TypeScript 需编译为 JavaScript 后交付。
    static let pluginLanguage = "javascript"

    /// 当前版本尚未提供插件运行时。
    static let isRuntimeAvailable = false
}

/// 插件可向宿主申请的权限。未在清单中声明并获得授权的能力不可调用。
nonisolated enum PluginPermission: String, CaseIterable, Codable, Identifiable, Sendable {
    case appRead = "app.read"
    case appControl = "app.control"
    case sessionsRead = "sessions.read"
    case sessionsWrite = "sessions.write"
    case commandsRead = "commands.read"
    case commandsTransform = "commands.transform"
    case commandsExecute = "commands.execute"
    case suggestionsProvide = "suggestions.provide"
    case outputRead = "output.read"
    case outputTransform = "output.transform"
    case errorsRead = "errors.read"
    case errorsExplain = "errors.explain"
    case historyRead = "history.read"
    case historyWrite = "history.write"
    case aliasesRead = "aliases.read"
    case aliasesWrite = "aliases.write"
    case workflowsRead = "workflows.read"
    case workflowsWrite = "workflows.write"
    case pathsRead = "paths.read"
    case pathsWrite = "paths.write"
    case themesRead = "themes.read"
    case themesWrite = "themes.write"
    case settingsRead = "settings.read"
    case settingsWrite = "settings.write"
    case storageRead = "storage.read"
    case storageWrite = "storage.write"
    case secretsRead = "secrets.read"
    case secretsWrite = "secrets.write"
    case eventsRead = "events.read"
    case eventsEmit = "events.emit"
    case notificationsShow = "notifications.show"
    case clipboardRead = "clipboard.read"
    case clipboardWrite = "clipboard.write"
    case remoteRead = "remote.read"
    case remoteExecute = "remote.execute"
    case terminalRead = "terminal.read"
    case terminalControl = "terminal.control"
    case environmentRead = "environment.read"
    case diagnosticsRead = "diagnostics.read"
    case diagnosticsWrite = "diagnostics.write"
    case networkAccess = "network.access"
    case uiOpen = "ui.open"
    case uiDialog = "ui.dialog"

    var id: String { rawValue }
}

/// 未来 JS/TS 插件清单的数据契约。
/// 文件读取、字段校验、权限授予与代码加载由未来的插件宿主负责。
nonisolated struct PluginManifest: Codable, Equatable, Sendable {
    let contractVersion: Int
    let identifier: String
    let name: String
    let version: String
    let extensionPoints: [PluginExtensionPoint]
    let entryPoint: String?
    let permissions: [PluginPermission]
    let description: String?
    let author: String?
    let homepage: String?
    let license: String?

    init(contractVersion: Int = PluginArchitecture.contractVersion,
         identifier: String,
         name: String,
         version: String,
         extensionPoints: [PluginExtensionPoint],
         entryPoint: String? = nil,
         permissions: [PluginPermission] = [],
         description: String? = nil,
         author: String? = nil,
         homepage: String? = nil,
         license: String? = nil) {
        self.contractVersion = contractVersion
        self.identifier = identifier
        self.name = name
        self.version = version
        self.extensionPoints = extensionPoints
        self.entryPoint = entryPoint
        self.permissions = permissions
        self.description = description
        self.author = author
        self.homepage = homepage
        self.license = license
    }

    private enum CodingKeys: String, CodingKey {
        case contractVersion, identifier, name, version, extensionPoints
        case entryPoint, permissions, description, author, homepage, license
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        contractVersion = try container.decodeIfPresent(Int.self, forKey: .contractVersion) ?? 1
        identifier = try container.decode(String.self, forKey: .identifier)
        name = try container.decode(String.self, forKey: .name)
        version = try container.decode(String.self, forKey: .version)
        extensionPoints = try container.decodeIfPresent(
            [PluginExtensionPoint].self, forKey: .extensionPoints) ?? []
        entryPoint = try container.decodeIfPresent(String.self, forKey: .entryPoint)
        permissions = try container.decodeIfPresent(
            [PluginPermission].self, forKey: .permissions) ?? []
        description = try container.decodeIfPresent(String.self, forKey: .description)
        author = try container.decodeIfPresent(String.self, forKey: .author)
        homepage = try container.decodeIfPresent(String.self, forKey: .homepage)
        license = try container.decodeIfPresent(String.self, forKey: .license)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(contractVersion, forKey: .contractVersion)
        try container.encode(identifier, forKey: .identifier)
        try container.encode(name, forKey: .name)
        try container.encode(version, forKey: .version)
        try container.encode(extensionPoints, forKey: .extensionPoints)
        try container.encodeIfPresent(entryPoint, forKey: .entryPoint)
        try container.encode(permissions, forKey: .permissions)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(author, forKey: .author)
        try container.encodeIfPresent(homepage, forKey: .homepage)
        try container.encodeIfPresent(license, forKey: .license)
    }
}

/// 为未来 JS/TS 插件预留的宿主扩展点。
/// 标识在契约版本内保持稳定；当前不会调用任何扩展实现。
nonisolated enum PluginExtensionPoint: String, CaseIterable, Codable, Identifiable, Sendable {
    case commandPreprocessing = "command.preprocess"
    case commandValidation = "command.validate"
    case commandSuggestions = "command.suggest"
    case commandRoute = "command.resolve-route"
    case outputFiltering = "output.filter"
    case outputRendering = "output.render"
    case errorExplanation = "error.explain"
    case errorRecovery = "error.recover"
    case aliasProvider = "alias.provide"
    case workflowProvider = "workflow.provide"
    case historyProvider = "history.provide"
    case pathProvider = "path.provide"
    case themeProvider = "theme.provide"
    case settingsProvider = "settings.provide"
    case actionProvider = "action.provide"
    case actionExecution = "action.execute"
    case diagnosticsProvider = "diagnostics.provide"
    case eventObserver = "event.observe"

    var id: String { rawValue }

    /// 调用该扩展点至少需要声明的权限；宿主在实现运行时按此校验。
    var requiredPermissions: [PluginPermission] {
        switch self {
        case .commandPreprocessing, .commandRoute:
            return [.commandsRead, .commandsTransform]
        case .commandValidation:
            return [.commandsRead]
        case .commandSuggestions:
            return [.suggestionsProvide]
        case .outputFiltering, .outputRendering:
            return [.outputRead, .outputTransform]
        case .errorExplanation, .errorRecovery:
            return [.errorsRead, .errorsExplain]
        case .aliasProvider:
            return [.aliasesRead]
        case .workflowProvider:
            return [.workflowsRead]
        case .historyProvider:
            return [.historyRead]
        case .pathProvider:
            return [.pathsRead]
        case .themeProvider:
            return [.themesRead]
        case .settingsProvider:
            return [.settingsRead]
        case .actionProvider:
            return [.appRead]
        case .actionExecution:
            return [.commandsRead, .commandsExecute]
        case .diagnosticsProvider:
            return [.diagnosticsWrite]
        case .eventObserver:
            return [.eventsRead]
        }
    }
}
