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
    private var payloadSent = false
    private var pendingPTYResize: (cols: Int, rows: Int)?
    private var pendingPTYInput = Data()
    private var pendingPTYInteractive = false
    private let lock = NSLock()

    nonisolated init() {}

    /// 普通命令。`validationCommand` 用于 root 包装后仍按原始命令做违禁词校验。
    func execute(command: String,
                 on host: RemoteHost,
                 kind: RemoteExecPayload.Kind = .command,
                 timeout: TimeInterval = 600,
                 validationCommand: String? = nil,
                 usePTY: Bool? = nil,
                 onOutput: ((Data) -> Void)? = nil,
                 onStart: ((String) -> Void)? = nil) async throws -> String {

        let id = UUID().uuidString
        lock.withLock {
            self.host = host
            commandId = id
            payloadSent = false
        }

        let payload = RemoteExecPayload(
            id: id,
            cmd: command,
            kind: kind.rawValue,
            timeout: timeout,
            validationCommand: validationCommand,
            resolve: kind == .command,
            usePTY: usePTY
        )
        return try await send(
            payload,
            on: host,
            onOutput: onOutput,
            onStart: onStart,
            onSent: { [weak self] in self?.markPayloadSent() }
        )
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

    /// 向当前 PTY 会话写入键盘输入。
    func writeInput(_ data: Data) {
        let target: (RemoteHost, String)? = lock.withLock {
            guard payloadSent, let host, let commandId else {
                pendingPTYInput.append(data)
                return nil
            }
            return (host, commandId)
        }
        if let target {
            RemoteClientManager.shared.client(for: target.0).sendPTYInput(
                id: target.1, data: data)
        }
    }

    /// 调整当前 PTY 会话的窗口大小。
    func resize(cols: Int, rows: Int) {
        let target: (RemoteHost, String)? = lock.withLock {
            guard payloadSent, let host, let commandId else {
                pendingPTYResize = (cols, rows)
                return nil
            }
            return (host, commandId)
        }
        if let target {
            RemoteClientManager.shared.client(for: target.0).sendPTYResize(
                id: target.1, cols: cols, rows: rows)
        }
    }

    /// 运行时检测到交互式输出后，让被控端取消这条命令的超时。
    func markInteractive() {
        let target: (RemoteHost, String)? = lock.withLock {
            guard payloadSent, let host, let commandId else {
                pendingPTYInteractive = true
                return nil
            }
            return (host, commandId)
        }
        if let target {
            RemoteClientManager.shared.client(for: target.0).markPTYInteractive(id: target.1)
        }
    }

    /// `exec-v2` 帧已发出后再发送 PTY 控制消息；否则被控端可能还没注册命令。
    private func markPayloadSent() {
        let pending: (RemoteHost, String, (cols: Int, rows: Int)?, Data, Bool)? = lock.withLock {
            guard let host, let commandId else { return nil }
            payloadSent = true
            let resize = pendingPTYResize
            let input = pendingPTYInput
            let interactive = pendingPTYInteractive
            pendingPTYResize = nil
            pendingPTYInput = Data()
            pendingPTYInteractive = false
            return (host, commandId, resize, input, interactive)
        }
        guard let pending else { return }
        let client = RemoteClientManager.shared.client(for: pending.0)
        if let resize = pending.2 {
            client.sendPTYResize(id: pending.1, cols: resize.cols, rows: resize.rows)
        }
        if pending.4 {
            client.markPTYInteractive(id: pending.1)
        }
        if !pending.3.isEmpty {
            client.sendPTYInput(id: pending.1, data: pending.3)
        }
    }

    private func send(_ payload: RemoteExecPayload,
                      on host: RemoteHost,
                      onOutput: ((Data) -> Void)? = nil,
                      onStart: ((String) -> Void)? = nil,
                      onSent: (() -> Void)? = nil) async throws -> String {
        let client = RemoteClientManager.shared.client(for: host)
        do {
            let output = try await client.execute(
                payload, onOutput: onOutput, onStart: onStart, onSent: onSent)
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
