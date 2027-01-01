//
//  RemoteClient.swift
//  RunProcess
//
//  每个远程主机一条常驻 SecureChannel，按 command id 复用/多路复用。
//  连接、心跳、超时、取消、流式输出都在这里统一处理。
//

import Foundation
import RemoteLinkKit
import RemoteProcessProtocol

// MARK: - 管理器

nonisolated final class RemoteClientManager: @unchecked Sendable {
    static let shared = RemoteClientManager()

    private var clients: [String: RemoteClient] = [:]
    private let lock = NSLock()

    private init() {}

    func client(for host: RemoteHost) -> RemoteClient {
        lock.lock()
        defer { lock.unlock() }
        if let existing = clients[host.id] {
            return existing
        }
        let client = RemoteClient(host: host)
        clients[host.id] = client
        return client
    }

    func invalidate(hostId: String) {
        let client: RemoteClient? = lock.withLock { clients.removeValue(forKey: hostId) }
        client?.shutdown()
    }

    func invalidateAll() {
        let all: [RemoteClient] = lock.withLock {
            let values = Array(clients.values)
            clients.removeAll()
            return values
        }
        all.forEach { $0.shutdown() }
    }
}

// MARK: - 单主机客户端

nonisolated final class RemoteClient: @unchecked Sendable {

    let host: RemoteHost

    private var channel: SecureChannel?
    private var connectingTask: Task<SecureChannel, Error>?
    private var heartbeatTask: Task<Void, Never>?
    private var lastPongAt = Date()

    private var pending: [String: PendingRequest] = [:]
    private var pingWaiters: [PingWaiter] = []
    private let secureReadyGate = SecureReadyGate()
    private var customSendTail: Task<Void, Never>?
    private let lock = NSLock()

    private static var maxOutputBytes: Int {
        AppEnvironment.storedInt(
            AppEnvironment.developerRemoteMaxOutputMBKey, default: 8, range: 1...100
        ) * 1024 * 1024
    }
    private static var heartbeatInterval: TimeInterval {
        AppEnvironment.storedDouble(
            AppEnvironment.developerRemoteHeartbeatIntervalKey, default: 20, range: 5...300
        )
    }
    private static var heartbeatTimeout: TimeInterval {
        AppEnvironment.storedDouble(
            AppEnvironment.developerRemoteHeartbeatTimeoutKey, default: 60, range: 10...600
        )
    }

    init(host: RemoteHost) {
        self.host = host
    }

    // MARK: - 生命周期

    func shutdown() {
        let (channel, task, heartbeat): (SecureChannel?, Task<SecureChannel, Error>?, Task<Void, Never>?) = lock.withLock {
            let c = self.channel
            let t = self.connectingTask
            let h = self.heartbeatTask
            self.channel = nil
            self.connectingTask = nil
            self.heartbeatTask = nil
            self.customSendTail = nil
            return (c, t, h)
        }
        heartbeat?.cancel()
        task?.cancel()
        if let channel {
            Task { await RemoteConnectionManager.shared.removeChannel(channel) }
        } else {
            Task { await RemoteConnectionManager.shared.removeChannel(for: host.id) }
        }
        failAll(RemoteExecError.connection(
            NSLocalizedString("error.remote.disconnected", comment: "")))
    }

    // MARK: - 建立连接

    /// `ensureChannel()` 在锁内要做的决定：直接复用、等待进行中的连接，或新建一个连接任务。
    private enum ChannelAttempt {
        case ready(SecureChannel)
        case joining(Task<SecureChannel, Error>)
        case started(Task<SecureChannel, Error>)
    }

    /// 在同步方法里完成判定和建任务，避免在 async 上下文直接调用 `NSLock.lock()`/`unlock()`
    ///（Swift 6 语言模式下会视为错误）。锁仍覆盖“检查 + 建任务”的整个过程，防止并发重复连接。
    private func makeChannelAttempt() -> ChannelAttempt {
        lock.withLock {
            if let channel {
                return .ready(channel)
            }
            if let existing = connectingTask {
                return .joining(existing)
            }

            let host = self.host
            RemoteDebugLog.write("client ensure \(host.host):\(host.port) hostId=\(host.id)")
            let task = Task<SecureChannel, Error> { [weak self] in
                let channel = try await RemoteConnectionManager.shared.makeChannel(for: host)
                await channel.setOnServerMessage { [weak self] message in
                    self?.handle(message)
                }
                await channel.setOnError { [weak self] error in
                    self?.handleChannelError(error)
                }
                await channel.start()

                // 第一条加密帧会被服务端用来完成绑定，不能承载真实命令。
                // 这里发一个不产生副作用的 client-hello，等服务端 secure-ready 后再返回。
                let hello: ClientMessage = .custom(type: "client-hello", payload: Data())
                guard let self else {
                    throw RemoteExecError.connection(
                        NSLocalizedString("error.remote.disconnected", comment: ""))
                }
                self.secureReadyGate.reset()
                do {
                    try await channel.send(hello)
                    try await self.waitForSecureReady()
                } catch {
                    await RemoteConnectionManager.shared.removeChannel(channel)
                    throw error
                }
                return channel
            }
            connectingTask = task
            return .started(task)
        }
    }

    private func ensureChannel() async throws -> SecureChannel {
        switch makeChannelAttempt() {
        case .ready(let channel):
            return channel

        case .joining(let task):
            return try await task.value

        case .started(let task):
            do {
                let channel = try await task.value
                lock.withLock {
                    self.channel = channel
                    self.connectingTask = nil
                    self.lastPongAt = Date()
                }
                startHeartbeat(channel)
                return channel
            } catch {
                lock.withLock { self.connectingTask = nil }
                throw (error as? RemoteExecError) ?? RemoteExecError.connection(error.localizedDescription)
            }
        }
    }

    private func startHeartbeat(_ channel: SecureChannel) {
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(Self.heartbeatInterval * 1_000_000_000))
                guard let self else { return }
                let lastPong = self.lock.withLock { self.lastPongAt }
                if Date().timeIntervalSince(lastPong) > Self.heartbeatTimeout {
                    self.handleChannelError(RemoteExecError.connection(
                        NSLocalizedString("error.remote.timeout", comment: "")))
                    return
                }
                do {
                    let ping: ClientMessage = .ping(timestamp: Date())
                    try await channel.send(ping)
                } catch {
                    self.handleChannelError(error)
                    return
                }
            }
        }
    }

    private func handleChannelError(_ error: Error) {
        lock.lock()
        let hadChannel = channel != nil
        channel = nil
        connectingTask = nil
        customSendTail = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        lock.unlock()

        secureReadyGate.fail(error)
        if hadChannel {
            Task { await RemoteConnectionManager.shared.removeChannel(for: host.id) }
        }
        failAll(RemoteExecError.connection(error.localizedDescription))
    }

    // MARK: - 执行

    /// 执行一个请求。`onStart` 在请求 id 生成、真正发出前调用，供 UI 取消；
    /// `onSent` 在请求帧写入通道后调用，用于发送依赖请求顺序的控制消息。
    func execute(_ payload: RemoteExecPayload,
                 onOutput: ((Data) -> Void)? = nil,
                 onStart: ((String) -> Void)? = nil,
                 onSent: (() -> Void)? = nil) async throws -> String {

        let channel = try await ensureChannel()
        let id = payload.id
        let pending = PendingRequest(
            id: id,
            timeout: payload.timeout,
            onOutput: onOutput,
            maxOutputBytes: Self.maxOutputBytes,
            onOverflow: { [weak self] in
                self?.cancel(id: id, sendRemote: true,
                             reason: RemoteExecError.server(
                                NSLocalizedString("error.remote.output.too.large", comment: "")))
            }
        )

        lock.withLock { self.pending[id] = pending }

        onStart?(id)
        scheduleTimeout(pending)

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending.install(continuation)
                Task {
                    do {
                        let data = try JSONEncoder().encode(payload)
                        let message: ClientMessage = .custom(
                            type: RemoteProtocolV2.execType,
                            payload: data
                        )
                        try await channel.send(message)
                        onSent?()
                    } catch {
                        self.complete(id: id, result: .failure(
                            RemoteExecError.connection(error.localizedDescription)))
                    }
                }
            }
        } onCancel: {
            self.cancel(id: id, sendRemote: true,
                        reason: RemoteExecError.cancelled)
        }
    }

    /// 发送取消并立即让本地等待结束。远端会杀进程组。
    func cancel(id: String, sendRemote: Bool) {
        cancel(id: id, sendRemote: sendRemote, reason: RemoteExecError.cancelled)
    }

    /// 把终端键盘输入发给指定 PTY 请求。
    func sendPTYInput(id: String, data: Data) {
        guard !data.isEmpty,
              let payload = try? JSONEncoder().encode(
                RemotePTYInputPayload(id: id, data: data)) else { return }
        sendCustom(type: "pty-input", payload: payload)
    }

    /// 把终端尺寸变化发给指定 PTY 请求。
    func sendPTYResize(id: String, cols: Int, rows: Int) {
        guard cols > 0, rows > 0,
              let payload = try? JSONEncoder().encode(
                RemotePTYResizePayload(id: id, cols: cols, rows: rows)) else { return }
        sendCustom(type: "pty-resize", payload: payload)
    }

    /// 告知被控端这条 PTY 命令已进入交互模式，不再按普通命令超时。
    func markPTYInteractive(id: String) {
        guard let payload = try? JSONEncoder().encode(
            RemotePTYInteractivePayload(id: id)) else { return }
        sendCustom(type: "pty-interactive", payload: payload)
    }

    private func sendCustom(type: String, payload: Data) {
        let channel = lock.withLock { self.channel }
        guard let channel else { return }
        let message: ClientMessage = .custom(type: type, payload: payload)
        lock.withLock {
            let previous = customSendTail
            customSendTail = Task {
                _ = await previous?.value
                try? await channel.send(message)
            }
        }
    }

    private func cancel(id: String, sendRemote: Bool, reason: RemoteExecError) {
        let p: PendingRequest? = lock.withLock { pending[id] }
        p?.markCancelled()
        if sendRemote, let channel = lock.withLock({ self.channel }) {
            let message: ClientMessage = .cancel(id: id)
            Task { try? await channel.send(message) }
        }
        complete(id: id, result: .failure(reason))
    }

    private func scheduleTimeout(_ pending: PendingRequest) {
        guard pending.timeout > 0 else { return }
        let id = pending.id
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let p: PendingRequest? = self.lock.withLock { self.pending[id] }
            p?.markTimedOut()
            if let channel = self.lock.withLock({ self.channel }) {
                let message: ClientMessage = .cancel(id: id)
                Task { try? await channel.send(message) }
            }
            self.complete(id: id, result: .failure(RemoteExecError.timeout))
        }
        pending.setTimeoutWork(work)
        // 服务端会按 timeout 自己杀；这里多等 5 秒兜底，防止服务端静默崩溃。
        DispatchQueue.global().asyncAfter(
            deadline: .now() + max(1, pending.timeout) + 5,
            execute: work
        )
    }

    // MARK: - 收消息

    private func handle(_ message: ServerMessage) {
        switch message {
        case .output(let id, _, let data):
            let p: PendingRequest? = lock.withLock { pending[id] }
            p?.append(data)

        case .done(let id, let exit, _):
            let p: PendingRequest? = lock.withLock { pending[id] }
            complete(id: id, result: Self.result(for: p, exitCode: exit))

        case .error(let id, let message):
            if let id {
                complete(id: id, result: .failure(RemoteExecError.server(message)))
            } else {
                failAll(RemoteExecError.server(message))
            }

        case .pong:
            lock.withLock { lastPongAt = Date() }
            resolvePing()

        case .custom(let type, _):
            if type == "secure-ready" {
                secureReadyGate.succeed()
            } else if type == "server-shutdown" {
                handleChannelError(RemoteExecError.connection(
                    NSLocalizedString("error.remote.disconnected", comment: "")))
            }

        default:
            break
        }
    }

    private static func result(for pending: PendingRequest?, exitCode: Int32) -> Result<String, Error> {
        guard let pending else {
            return .failure(RemoteExecError.server(
                NSLocalizedString("error.remote.unexpected.response", comment: "")))
        }
        let text = pending.outputText
        if pending.isCancelled {
            return .failure(RemoteExecError.cancelled)
        }
        if pending.isTimedOut {
            return .failure(RemoteExecError.timeout)
        }
        if exitCode != 0 {
            let message = text.isEmpty
                ? String(format: NSLocalizedString("error.exit.code", comment: ""), Int(exitCode))
                : text
            return .failure(RemoteExecError.commandFailed(exitCode: exitCode, message: message))
        }
        return .success(text)
    }

    private func complete(id: String, result: Result<String, Error>) {
        let p: PendingRequest? = lock.withLock { pending.removeValue(forKey: id) }
        p?.finish(result)
    }

    private func failAll(_ error: Error) {
        let all: [PendingRequest] = lock.withLock {
            let values = Array(pending.values)
            pending.removeAll()
            return values
        }
        all.forEach { $0.finish(.failure(error)) }
        resolvePing(error: error)
    }

    private func waitForSecureReady() async throws {
        try await withCheckedThrowingContinuation { continuation in
            secureReadyGate.wait(continuation)
        }
    }

    // MARK: - Ping

    /// 用于设置页的“测试连接”。返回往返延迟（秒）。
    func ping() async throws -> TimeInterval {
        let channel = try await ensureChannel()
        let start = Date()

        return try await withCheckedThrowingContinuation { continuation in
            let waiter = PingWaiter(continuation: continuation, startedAt: start)
            lock.lock()
            pingWaiters.append(waiter)
            lock.unlock()

            let work = DispatchWorkItem { [weak self] in
                self?.removePingWaiter(waiter, error: RemoteExecError.timeout)
            }
            waiter.timeoutWork = work
            DispatchQueue.global().asyncAfter(deadline: .now() + 4, execute: work)

            Task {
                do {
                    let ping: ClientMessage = .ping(timestamp: start)
                    try await channel.send(ping)
                } catch {
                    self.removePingWaiter(waiter, error: error)
                }
            }
        }
    }

    private func resolvePing() {
        let waiter: PingWaiter? = lock.withLock {
            pingWaiters.isEmpty ? nil : pingWaiters.removeFirst()
        }
        waiter?.finish(.success(Date().timeIntervalSince(waiter!.startedAt)))
    }

    private func removePingWaiter(_ waiter: PingWaiter, error: Error) {
        lock.lock()
        pingWaiters.removeAll { $0 === waiter }
        lock.unlock()
        waiter.finish(.failure(error))
    }

    private func resolvePing(error: Error) {
        let all: [PingWaiter] = lock.withLock {
            let values = pingWaiters
            pingWaiters.removeAll()
            return values
        }
        all.forEach { $0.finish(.failure(error)) }
    }
}

// MARK: - 加密通道就绪

private nonisolated final class SecureReadyGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var result: Result<Void, Error>?
    private var timeoutWork: DispatchWorkItem?

    func wait(_ continuation: CheckedContinuation<Void, Error>) {
        let immediate: Result<Void, Error>? = lock.withLock {
            if let result { return result }
            self.continuation = continuation
            return nil
        }
        if let immediate {
            Self.resume(continuation, with: immediate)
            return
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let c: CheckedContinuation<Void, Error>? = self.lock.withLock {
                guard self.result == nil else { return nil }
                self.result = .failure(RemoteExecError.timeout)
                let c = self.continuation
                self.continuation = nil
                return c
            }
            if let c { Self.resume(c, with: .failure(RemoteExecError.timeout)) }
        }
        timeoutWork = work
        DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: work)
    }

    func succeed() {
        finish(.success(()))
    }

    func fail(_ error: Error) {
        finish(.failure(error))
    }

    func reset() {
        lock.withLock {
            result = nil
            continuation = nil
            timeoutWork?.cancel()
            timeoutWork = nil
        }
    }

    private func finish(_ result: Result<Void, Error>) {
        let c: CheckedContinuation<Void, Error>? = lock.withLock {
            guard self.result == nil else { return nil }
            self.result = result
            let c = self.continuation
            self.continuation = nil
            return c
        }
        timeoutWork?.cancel()
        if let c { Self.resume(c, with: result) }
    }

    private static func resume(_ c: CheckedContinuation<Void, Error>,
                               with result: Result<Void, Error>) {
        switch result {
        case .success: c.resume()
        case .failure(let error): c.resume(throwing: error)
        }
    }
}

// MARK: - 在途请求

private nonisolated final class PendingRequest: @unchecked Sendable {
    let id: String
    let timeout: TimeInterval
    let onOutput: ((Data) -> Void)?
    let maxOutputBytes: Int
    let onOverflow: (() -> Void)?

    private let lock = NSLock()
    private var buffer = Data()
    private var truncated = false
    private var finished = false
    private var cancelled = false
    private var timedOut = false
    private var continuation: CheckedContinuation<String, Error>?
    private var storedResult: Result<String, Error>?
    private var timeoutWork: DispatchWorkItem?

    init(id: String,
         timeout: TimeInterval,
         onOutput: ((Data) -> Void)?,
         maxOutputBytes: Int,
         onOverflow: (() -> Void)?) {
        self.id = id
        self.timeout = timeout
        self.onOutput = onOutput
        self.maxOutputBytes = maxOutputBytes
        self.onOverflow = onOverflow
    }

    var outputText: String {
        lock.withLock { String(decoding: buffer, as: UTF8.self) }
    }
    var isCancelled: Bool { lock.withLock { cancelled } }
    var isTimedOut: Bool { lock.withLock { timedOut } }

    func install(_ continuation: CheckedContinuation<String, Error>) {
        let immediate: Result<String, Error>? = lock.withLock {
            if let storedResult { return storedResult }
            self.continuation = continuation
            return nil
        }
        if let immediate {
            switch immediate {
            case .success(let text): continuation.resume(returning: text)
            case .failure(let error): continuation.resume(throwing: error)
            }
        }
    }

    func setTimeoutWork(_ work: DispatchWorkItem) {
        lock.withLock { timeoutWork = work }
    }

    func markCancelled() { lock.withLock { cancelled = true } }
    func markTimedOut() { lock.withLock { timedOut = true } }

    func append(_ data: Data) {
        let overflow: Bool = lock.withLock {
            guard !finished else { return false }
            if buffer.count + data.count > maxOutputBytes {
                let room = max(0, maxOutputBytes - buffer.count)
                if room > 0 { buffer.append(data.prefix(room)) }
                if !truncated {
                    truncated = true
                    return true
                }
                return false
            }
            buffer.append(data)
            return false
        }
        onOutput?(data)
        if overflow { onOverflow?() }
    }

    func finish(_ result: Result<String, Error>) {
        let (cont, alreadyFinished): (CheckedContinuation<String, Error>?, Bool) = lock.withLock {
            guard !finished else { return (nil, true) }
            finished = true
            let c = continuation
            continuation = nil
            if c == nil { storedResult = result }
            return (c, false)
        }
        timeoutWork?.cancel()
        guard !alreadyFinished, let cont else { return }

        switch result {
        case .success(let text):
            cont.resume(returning: text)
        case .failure(let error):
            cont.resume(throwing: error)
        }
    }
}

private nonisolated final class PingWaiter: @unchecked Sendable {
    let continuation: CheckedContinuation<TimeInterval, Error>
    let startedAt: Date
    var timeoutWork: DispatchWorkItem?
    private let lock = NSLock()
    private var finished = false

    init(continuation: CheckedContinuation<TimeInterval, Error>, startedAt: Date) {
        self.continuation = continuation
        self.startedAt = startedAt
    }

    func finish(_ result: Result<TimeInterval, Error>) {
        let shouldResume: Bool = lock.withLock {
            guard !finished else { return false }
            finished = true
            return true
        }
        guard shouldResume else { return }
        timeoutWork?.cancel()
        switch result {
        case .success(let value): continuation.resume(returning: value)
        case .failure(let error): continuation.resume(throwing: error)
        }
    }
}
