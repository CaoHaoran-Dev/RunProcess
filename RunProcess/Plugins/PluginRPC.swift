//
//  PluginRPC.swift
//  RunProcess
//
//  JS/TS 插件宿主的 JSON-RPC 2.0 消息与宿主方法目录。
//  当前只定义传输契约，不包含调度、权限执行或 JS 运行时。
//

import Foundation

/// 可无损表示 JSON 的桥接值，供 JS/TS 与宿主交换参数和结果。
nonisolated enum PluginJSONValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([PluginJSONValue])
    case object([String: PluginJSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([PluginJSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: PluginJSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Unsupported JSON value")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

nonisolated struct PluginRPCRequest: Codable, Equatable, Sendable {
    let jsonrpc: String
    let id: String
    let method: String
    let params: PluginJSONValue?

    init(id: String, method: String, params: PluginJSONValue? = nil) {
        self.jsonrpc = "2.0"
        self.id = id
        self.method = method
        self.params = params
    }
}

nonisolated struct PluginRPCNotification: Codable, Equatable, Sendable {
    let jsonrpc: String
    let method: String
    let params: PluginJSONValue?

    init(method: String, params: PluginJSONValue? = nil) {
        self.jsonrpc = "2.0"
        self.method = method
        self.params = params
    }
}

nonisolated struct PluginRPCError: Codable, Equatable, Sendable {
    let code: Int
    let message: String
    let data: PluginJSONValue?

    init(code: PluginRPCErrorCode, message: String, data: PluginJSONValue? = nil) {
        self.code = code.rawValue
        self.message = message
        self.data = data
    }
}

nonisolated struct PluginRPCResponse: Codable, Equatable, Sendable {
    let jsonrpc: String
    let id: String?
    let result: PluginJSONValue?
    let error: PluginRPCError?

    static func success(id: String, result: PluginJSONValue) -> PluginRPCResponse {
        PluginRPCResponse(jsonrpc: "2.0", id: id, result: result, error: nil)
    }

    static func failure(id: String? = nil, error: PluginRPCError) -> PluginRPCResponse {
        PluginRPCResponse(jsonrpc: "2.0", id: id, result: nil, error: error)
    }
}

nonisolated enum PluginRPCErrorCode: Int, CaseIterable, Codable, Sendable {
    case parseError = -32700
    case invalidRequest = -32600
    case methodNotFound = -32601
    case invalidParams = -32602
    case internalError = -32603
    case pluginError = -32000
    case permissionDenied = -32001
    case cancelled = -32002
    case timeout = -32003
    case unavailable = -32004
    case invalidManifest = -32010
    case unsupportedContract = -32011
    case limitExceeded = -32012
}

/// JS/TS 插件可调用的宿主方法目录，与 PluginAPI/runprocess-plugin-api.d.ts 的 PluginHost 对齐。
nonisolated enum PluginHostMethod: String, CaseIterable, Codable, Sendable {
    case appGetInfo = "app.getInfo"
    case appGetPaths = "app.getPaths"
    case appGetState = "app.getState"
    case permissionsList = "permissions.list"
    case permissionsHas = "permissions.has"
    case permissionsAssert = "permissions.assert"
    case sessionsList = "sessions.list"
    case sessionsGetActive = "sessions.getActive"
    case sessionsGet = "sessions.get"
    case sessionsCreate = "sessions.create"
    case sessionsActivate = "sessions.activate"
    case sessionsClose = "sessions.close"
    case sessionsRename = "sessions.rename"
    case commandsExecute = "commands.execute"
    case commandsCancel = "commands.cancel"
    case commandsGetActiveExecutions = "commands.getActiveExecutions"
    case commandsGetSessionContext = "commands.getSessionContext"
    case commandsReadInput = "commands.readInput"
    case commandsWriteInput = "commands.writeInput"
    case commandsPreviewPreprocessing = "commands.previewPreprocessing"
    case historyList = "history.list"
    case historySearch = "history.search"
    case historyRecord = "history.record"
    case historyRemove = "history.remove"
    case historyClear = "history.clear"
    case historyCount = "history.count"
    case aliasesList = "aliases.list"
    case aliasesGet = "aliases.get"
    case aliasesSet = "aliases.set"
    case aliasesRemove = "aliases.remove"
    case aliasesMatch = "aliases.match"
    case aliasesExpand = "aliases.expand"
    case aliasesClear = "aliases.clear"
    case workflowsList = "workflows.list"
    case workflowsGet = "workflows.get"
    case workflowsSet = "workflows.set"
    case workflowsRemove = "workflows.remove"
    case workflowsMatch = "workflows.match"
    case workflowsExpand = "workflows.expand"
    case workflowsClear = "workflows.clear"
    case pathsList = "paths.list"
    case pathsResolve = "paths.resolve"
    case pathsAdd = "paths.add"
    case pathsRemove = "paths.remove"
    case pathsReplaceAll = "paths.replaceAll"
    case pathsClear = "paths.clear"
    case themesGetCurrent = "themes.getCurrent"
    case themesList = "themes.list"
    case themesGet = "themes.get"
    case themesApply = "themes.apply"
    case themesReload = "themes.reload"
    case settingsGet = "settings.get"
    case settingsGetBoolean = "settings.getBoolean"
    case settingsGetNumber = "settings.getNumber"
    case settingsGetString = "settings.getString"
    case settingsGetAll = "settings.getAll"
    case settingsSet = "settings.set"
    case settingsDelete = "settings.delete"
    case settingsClear = "settings.clear"
    case storageGetDirectory = "storage.getDirectory"
    case storageExists = "storage.exists"
    case storageStat = "storage.stat"
    case storageList = "storage.list"
    case storageReadText = "storage.readText"
    case storageWriteText = "storage.writeText"
    case storageReadBytes = "storage.readBytes"
    case storageWriteBytes = "storage.writeBytes"
    case storageCreateDirectory = "storage.createDirectory"
    case storageRemove = "storage.remove"
    case secretsListKeys = "secrets.listKeys"
    case secretsHas = "secrets.has"
    case secretsGet = "secrets.get"
    case secretsSet = "secrets.set"
    case secretsDelete = "secrets.delete"
    case eventsOn = "events.on"
    case eventsOnce = "events.once"
    case eventsOff = "events.off"
    case eventsEmit = "events.emit"
    case eventsListTypes = "events.listTypes"
    case notificationsShow = "notifications.show"
    case notificationsDismiss = "notifications.dismiss"
    case notificationsList = "notifications.list"
    case clipboardReadText = "clipboard.readText"
    case clipboardWriteText = "clipboard.writeText"
    case clipboardClear = "clipboard.clear"
    case uiOpenURL = "ui.openURL"
    case uiRevealPath = "ui.revealPath"
    case uiShowToast = "ui.showToast"
    case uiChooseFile = "ui.chooseFile"
    case uiChooseFiles = "ui.chooseFiles"
    case uiChooseDirectory = "ui.chooseDirectory"
    case remoteListHosts = "remote.listHosts"
    case remoteGetActiveHost = "remote.getActiveHost"
    case remoteSetActiveHost = "remote.setActiveHost"
    case remoteExecute = "remote.execute"
    case remoteCancel = "remote.cancel"
    case remoteGetStatus = "remote.getStatus"
    case remoteConnect = "remote.connect"
    case remoteDisconnect = "remote.disconnect"
    case diagnosticsLog = "diagnostics.log"
    case diagnosticsMetric = "diagnostics.metric"
    case diagnosticsTrace = "diagnostics.trace"
    case diagnosticsSnapshot = "diagnostics.snapshot"
    case environmentGetVariable = "environment.getVariable"
    case environmentListVariables = "environment.listVariables"
    case environmentGetWorkingDirectory = "environment.getWorkingDirectory"
    case environmentGetHomeDirectory = "environment.getHomeDirectory"
    case environmentGetLocale = "environment.getLocale"
    case environmentGetOperatingSystem = "environment.getOperatingSystem"
    case environmentGetSnapshot = "environment.getSnapshot"
    case localizationCurrentLocale = "localization.currentLocale"
    case localizationSupportedLocales = "localization.supportedLocales"
    case localizationRegisterMessages = "localization.registerMessages"
    case localizationTranslate = "localization.translate"
    case timersSetTimeout = "timers.setTimeout"
    case timersSetInterval = "timers.setInterval"
    case timersClearTimeout = "timers.clearTimeout"
    case timersClearInterval = "timers.clearInterval"
    case timersSleep = "timers.sleep"
    case timersNow = "timers.now"
    case networkRequest = "network.request"
    case networkRequestText = "network.requestText"
    case terminalGetState = "terminal.getState"
    case terminalGetScreenText = "terminal.getScreenText"
    case terminalSendInput = "terminal.sendInput"
    case terminalSendLine = "terminal.sendLine"
    case terminalResize = "terminal.resize"
    case terminalClear = "terminal.clear"
}
