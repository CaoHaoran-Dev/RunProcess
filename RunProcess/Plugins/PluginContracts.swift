//
//  PluginContracts.swift
//  RunProcess
//
//  未来插件系统的稳定契约。
//  当前只保留清单模型与扩展点标识，不包含加载、安装或执行逻辑。
//

import Foundation

nonisolated enum PluginArchitecture {
    /// 清单字段与扩展点标识的兼容版本；破坏性调整必须递增。
    static let contractVersion = 1

    /// 未来插件清单在插件目录中使用的文件名。
    static let manifestFilename = "plugin.yml"

    /// 当前版本尚未提供插件运行时。
    static let isRuntimeAvailable = false
}

/// 未来插件清单的数据契约。
/// 这里只定义可序列化结构；文件读取、校验与授权由未来的插件宿主负责。
nonisolated struct PluginManifest: Codable, Equatable, Sendable {
    let contractVersion: Int
    let identifier: String
    let name: String
    let version: String
    let extensionPoints: [PluginExtensionPoint]

    init(contractVersion: Int = PluginArchitecture.contractVersion,
         identifier: String,
         name: String,
         version: String,
         extensionPoints: [PluginExtensionPoint]) {
        self.contractVersion = contractVersion
        self.identifier = identifier
        self.name = name
        self.version = version
        self.extensionPoints = extensionPoints
    }
}

/// 为未来插件预留的宿主扩展点。
/// 标识在契约版本内保持稳定；当前不会调用任何扩展实现。
nonisolated enum PluginExtensionPoint: String, CaseIterable, Codable, Identifiable, Sendable {
    case commandPreprocessing = "command.preprocess"
    case commandSuggestions = "command.suggest"
    case outputRendering = "output.render"
    case errorExplanation = "error.explain"

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .commandPreprocessing: return "developer.plugin.extension.commandPreprocessing.title"
        case .commandSuggestions: return "developer.plugin.extension.commandSuggestions.title"
        case .outputRendering: return "developer.plugin.extension.outputRendering.title"
        case .errorExplanation: return "developer.plugin.extension.errorExplanation.title"
        }
    }

    var summaryKey: String {
        switch self {
        case .commandPreprocessing: return "developer.plugin.extension.commandPreprocessing.summary"
        case .commandSuggestions: return "developer.plugin.extension.commandSuggestions.summary"
        case .outputRendering: return "developer.plugin.extension.outputRendering.summary"
        case .errorExplanation: return "developer.plugin.extension.errorExplanation.summary"
        }
    }
}
