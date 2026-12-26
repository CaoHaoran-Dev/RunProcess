//
//  RemoteExecPayload.swift
//  RunProcess
//
//  通过 `ClientMessage.custom(type: "exec-v2")` 传递的执行请求。
//  从 v1 的“只有 id/cmd/kind”扩展为结构化请求，避免服务端再解析字符串子命令。
//

import Foundation

nonisolated struct RemoteExecPayload: Codable {
    let id: String
    /// 真正要执行的命令。root 执行时这里是客户端拼好的 AppleScript。
    let cmd: String
    let kind: String
    let timeout: TimeInterval

    /// 用于权限/违禁词校验的原始命令。root 的 `cmd` 是包装后的脚本，
    /// 必须用这个字段校验用户真正要求的内容，否则违禁词会失效。
    var validationCommand: String? = nil

    /// alias / history 的 action；workflow 的 name 也可以复用 name。
    var action: String? = nil
    var name: String? = nil
    var value: String? = nil
    var query: String? = nil
    var limit: Int? = nil

    /// 是否让被控端用**它自己的**别名/工作流展开命令。
    var resolve: Bool? = nil

    /// 是否请求被控端通过伪终端执行。nil 表示沿用被控端自己的 PTY 设置。
    var usePTY: Bool? = nil

    enum Kind: String, Codable {
        case command
        case sudo
        case workflow
        case alias
        case history
        case file
    }

    var execKind: Kind {
        Kind(rawValue: kind) ?? .command
    }

    var shouldResolve: Bool { resolve ?? false }
    var validation: String { validationCommand ?? cmd }
}

/// 客户端发往被控端的 PTY 输入。
nonisolated struct RemotePTYInputPayload: Codable, Sendable {
    let id: String
    let data: Data
}

/// 客户端发往被控端的 PTY 窗口尺寸变更。
nonisolated struct RemotePTYResizePayload: Codable, Sendable {
    let id: String
    let cols: Int
    let rows: Int
}

/// 客户端告诉被控端：这条命令已经切换到交互模式，取消超时。
nonisolated struct RemotePTYInteractivePayload: Codable, Sendable {
    let id: String
}

/// 远程历史查询的返回项。用 JSON 传，避免再做 "count\tcommand" 的字符串解析。
nonisolated struct RemoteHistoryItem: Codable, Sendable {
    let command: String
    let count: Int
    let lastUsed: Date
}
