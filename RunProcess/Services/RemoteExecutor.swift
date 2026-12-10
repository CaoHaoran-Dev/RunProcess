//
//  RemoteExecutor.swift
//  RunProcess
//
//  远程执行门面。真正的连接复用/多路复用/流式输出在 RemoteClient。
//

import Foundation
import RemoteLinkKit
import RemoteProcessProtocol

nonisolated final class RemoteExecutor {

    private var host: RemoteHost?
    private var commandId: String?
    private let lock = NSLock()

    nonisolated init() {}

    /// 普通命令。`validationCommand` 用于 root 包装后仍按原始命令做违禁词校验。
    func execute(command: String,
                 on host: RemoteHost,
                 kind: RemoteExecPayload.Kind = .command,
                 timeout: TimeInterval = 600,
                 validationCommand: String? = nil,
                 onOutput: ((Data) -> Void)? = nil,
                 onStart: ((String) -> Void)? = nil) async throws -> String {

        let id = UUID().uuidString
        lock.withLock {
            self.host = host
            commandId = id
        }

        let payload = RemoteExecPayload(
            id: id,
            cmd: command,
            kind: kind.rawValue,
            timeout: timeout,
            validationCommand: validationCommand,
            resolve: kind == .command
        )
        return try await send(payload, on: host, onOutput: onOutput, onStart: onStart)
    }

    func executeWorkflow(name: String,
                         arguments: String,
                         on host: RemoteHost,
                         timeout: TimeInterval = 600,
                         onOutput: ((Data) -> Void)? = nil,
                         onStart: ((String) -> Void)? = nil) async throws -> String {
        let id = UUID().uuidString
        lock.withLock {
            self.host = host
            commandId = id
        }
        let payload = RemoteExecPayload(
            id: id,
            cmd: arguments,
            kind: RemoteExecPayload.Kind.workflow.rawValue,
            timeout: timeout,
            validationCommand: name,
            action: "run",
            name: name
        )
        return try await send(payload, on: host, onOutput: onOutput, onStart: onStart)
    }

    func alias(action: String,
               name: String? = nil,
               value: String? = nil,
               on host: RemoteHost,
               timeout: TimeInterval = 30) async throws -> String {
        let payload = RemoteExecPayload(
            id: UUID().uuidString,
            cmd: "",
            kind: RemoteExecPayload.Kind.alias.rawValue,
            timeout: timeout,
            validationCommand: name,
            action: action,
            name: name,
            value: value
        )
        return try await send(payload, on: host)
    }

    func history(action: String,
                 query: String? = nil,
                 limit: Int? = nil,
                 on host: RemoteHost,
                 timeout: TimeInterval = 30) async throws -> String {
        let payload = RemoteExecPayload(
            id: UUID().uuidString,
            cmd: "",
            kind: RemoteExecPayload.Kind.history.rawValue,
            timeout: timeout,
            validationCommand: query,
            action: action,
            query: query,
            limit: limit
        )
        return try await send(payload, on: host)
    }

    func file(action: String,
              path: String,
              content: String? = nil,
              on host: RemoteHost,
              timeout: TimeInterval = 30) async throws -> String {
        let payload = RemoteExecPayload(
            id: UUID().uuidString,
            cmd: "",
            kind: RemoteExecPayload.Kind.file.rawValue,
            timeout: timeout,
            validationCommand: path,
            action: action,
            name: path,
            value: content
        )
        return try await send(payload, on: host)
    }

    /// 取消当前实例最近一次请求。
    func cancel() {
        let (host, commandId): (RemoteHost?, String?) = lock.withLock {
            (self.host, self.commandId)
        }
        guard let host, let commandId else { return }
        RemoteClientManager.shared.client(for: host).cancel(id: commandId, sendRemote: true)
    }

    private func send(_ payload: RemoteExecPayload,
                      on host: RemoteHost,
                      onOutput: ((Data) -> Void)? = nil,
                      onStart: ((String) -> Void)? = nil) async throws -> String {
        let client = RemoteClientManager.shared.client(for: host)
        do {
            let output = try await client.execute(payload, onOutput: onOutput, onStart: onStart)
            await MainActor.run { RemoteHostStore.shared.touch(id: host.id) }
            return output
        } catch let error as RemoteExecError {
            throw error
        } catch {
            throw RemoteExecError.connection(error.localizedDescription)
        }
    }
}

/// 远程执行错误。区分「连接层」「已执行但失败」「业务/超时/取消」。
nonisolated enum RemoteExecError: Error, LocalizedError {
    case connection(String)
    case commandFailed(exitCode: Int32, message: String)
    case server(String)
    case timeout
    case cancelled

    var isRetryable: Bool {
        if case .connection = self { return true }
        return false
    }

    var errorDescription: String? {
        switch self {
        case .connection(let m): return m
        case .commandFailed(_, let m): return m
        case .server(let m): return m
        case .timeout: return NSLocalizedString("error.remote.timeout", comment: "")
        case .cancelled: return NSLocalizedString("output.cancelled", comment: "")
        }
    }

    var exitCode: Int32? {
        if case .commandFailed(let code, _) = self { return code }
        return nil
    }
}
