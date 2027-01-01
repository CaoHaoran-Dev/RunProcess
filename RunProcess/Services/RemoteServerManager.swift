//
//  RemoteServerManager.swift
//  RunProcess
//
//  Created by Haoran on 2026/11/7.
//

import Foundation
import Network
import RemoteLinkKit
import RemoteProcessProtocol
internal import AppKit

nonisolated final class RemoteServerManager: @unchecked Sendable {
    static let shared = RemoteServerManager()

    private struct ActiveChannel {
        let channel: SecureChannel
        let clientId: String
        let connection: NWConnection
        let ip: String
    }

    private struct PendingSession {
        let cipher: AESGCMCipher
        let clientId: String
        let createdAt: Date
        let clientIP: String
    }

    private struct PairingSession {
        let codeObj: PairingCode
        let serverId: String
        let nonce: Data
        let sessionId: String
        let createdAt: Date
    }

    private enum PTYControlAction {
        case input(Data)
        case resize(cols: Int, rows: Int)
        case interactive
    }

    private struct PendingPTYControl {
        let clientId: String
        var actions: [PTYControlAction]
        let createdAt: Date

        init(clientId: String, action: PTYControlAction) {
            self.clientId = clientId
            self.actions = [action]
            self.createdAt = Date()
        }
    }

    private final class RunningCommand: @unchecked Sendable {
        let process: Process?
        let clientId: String
        let startedAt = Date()
        let maxOutputBytes = AppEnvironment.storedInt(
            AppEnvironment.developerRemoteMaxOutputMBKey, default: 8, range: 1...100
        ) * 1024 * 1024

        private let lock = NSLock()
        private var bytes = 0
        private var cancelled = false
        private var timedOut = false
        private var truncated = false
        private var truncationReported = false
        private var finished = false
        private var interactive = false
        private var timeoutWork: DispatchWorkItem?
        private var ptyExecution: PTYCommandRunner.Execution?
        private var pendingPTYActions: [PTYControlAction] = []

        init(process: Process, clientId: String) {
            self.process = process
            self.clientId = clientId
        }

        init(ptyClientId clientId: String) {
            self.process = nil
            self.clientId = clientId
        }

        var isCancelled: Bool { lock.withLock { cancelled } }
        var isTimedOut: Bool { lock.withLock { timedOut } }
        var isTruncated: Bool { lock.withLock { truncated } }
        var isFinished: Bool { lock.withLock { finished } }

        func markCancelled() { lock.withLock { cancelled = true } }
        func markTimedOut() { lock.withLock { timedOut = true } }
        func markFinished() { lock.withLock { finished = true } }
        func markInteractive() {
            let work: DispatchWorkItem? = lock.withLock {
                interactive = true
                let current = timeoutWork
                timeoutWork = nil
                return current
            }
            work?.cancel()
        }

        func setTimeoutWork(_ work: DispatchWorkItem) {
            let shouldCancel: Bool = lock.withLock {
                if interactive {
                    return true
                }
                timeoutWork = work
                return false
            }
            if shouldCancel { work.cancel() }
        }

        func cancelTimeout() {
            let work: DispatchWorkItem? = lock.withLock {
                let current = timeoutWork
                timeoutWork = nil
                return current
            }
            work?.cancel()
        }

        func attachPTY(_ execution: PTYCommandRunner.Execution) {
            lock.withLock {
                ptyExecution = execution
                let pending = pendingPTYActions
                pendingPTYActions.removeAll()
                for action in pending {
                    Self.apply(action, to: execution)
                }
            }
        }

        func cancelTargets() -> (Process?, PTYCommandRunner.Execution?) {
            lock.withLock { (process, ptyExecution) }
        }

        func writePTY(_ data: Data) {
            lock.withLock {
                if let ptyExecution {
                    ptyExecution.write(data)
                } else {
                    pendingPTYActions.append(.input(data))
                }
            }
        }

        func resizePTY(cols: Int, rows: Int) {
            guard cols > 0, rows > 0 else { return }
            lock.withLock {
                if let ptyExecution {
                    ptyExecution.resize(cols: cols, rows: rows)
                } else {
                    pendingPTYActions.append(.resize(cols: cols, rows: rows))
                }
            }
        }

        func applyPTY(_ action: PTYControlAction) {
            switch action {
            case .input(let data):
                writePTY(data)
            case .resize(let cols, let rows):
                resizePTY(cols: cols, rows: rows)
            case .interactive:
                markInteractive()
            }
        }

        private static func apply(_ action: PTYControlAction,
                                  to execution: PTYCommandRunner.Execution) {
            switch action {
            case .input(let data):
                execution.write(data)
            case .resize(let cols, let rows):
                execution.resize(cols: cols, rows: rows)
            case .interactive:
                execution.markInteractive()
            }
        }

        /// 返回 true 表示还可以继续发送；false 表示刚越过上限。
        func append(_ count: Int) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if bytes + count > maxOutputBytes {
                truncated = true
                return false
            }
            bytes += count
            return true
        }

        /// 只返回一次 true，避免超过上限后每个 chunk 都发一遍截断提示。
        func markTruncationReported() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if truncationReported { return false }
            truncationReported = true
            return true
        }
    }

    /// 串行发送命令帧，保证 PTY 输出顺序与 done/error 的收尾顺序一致。
    private final class OrderedServerSender: @unchecked Sendable {
        private let channel: SecureChannel
        private let lock = NSLock()
        private var tail: Task<Void, Never>?

        init(channel: SecureChannel) {
            self.channel = channel
        }

        func send(_ message: ServerMessage) {
            lock.withLock {
                let previous = tail
                tail = Task {
                    _ = await previous?.value
                    try? await channel.send(message)
                }
            }
        }
    }

    private let lock = NSLock()
    private var activeChannels: [ActiveChannel] = []
    private var activeConnections: [ObjectIdentifier: NWConnection] = [:]
    private var pendingSessions: [String: PendingSession] = [:]
    private var pairingSessions: [String: PairingSession] = [:]
    private var runningCommands: [String: RunningCommand] = [:]
    private var pendingPTYControls: [String: PendingPTYControl] = [:]

    /// 默认端口；测试可以改成随机高位端口，避免与本机正在运行的 App 冲突。
    static var webSocketPort: UInt16 = 52731
    static var pairingPort: UInt16 = 52732

    private var wsListener: NWListener?
    private var pairingServer: HTTPPairingServer?

    /// 调试页展示服务器监听状态。
    var isRunning: Bool { wsListener != nil }

    private var lastHelloAt = Date.distantPast
    private var lastPairingNotificationAt = Date.distantPast
    private static let pendingSessionTTL: TimeInterval = 300
    private static let pairingSessionTTL: TimeInterval = 600

    private init() {}

    static var bonjourServiceName: String {
        Host.current().localizedName ?? "RunProcess Mac"
    }

    // MARK: - Lifecycle

    func start() {
        guard wsListener == nil else { return }
        print("Starting Remote Server v\(RemoteProtocolV2.version)...")
        RemoteDebugLog.write("server start ws=\(Self.webSocketPort) pair=\(Self.pairingPort)")
        startPairingServer()
        startWebSocketServer()
    }

    func stop() {
        print("Stopping Remote Server...")
        wsListener?.cancel()
        wsListener = nil
        pairingServer?.stop()
        pairingServer = nil

        let connections: [NWConnection] = lock.withLock {
            let values = Array(activeConnections.values)
            activeConnections.removeAll()
            activeChannels.removeAll()
            pendingSessions.removeAll()
            pairingSessions.removeAll()
            return values
        }
        connections.forEach { $0.cancel() }
        cancelAllRunningCommands()
    }

    /// 撤销某个客户端的权限时调用：断开连接并杀掉它在跑的命令。
    func disconnectClient(clientId: String) {
        let connections: [NWConnection] = lock.withLock {
            let matched = activeChannels.filter { $0.clientId == clientId }
            activeChannels.removeAll { $0.clientId == clientId }
            var result: [NWConnection] = []
            for entry in matched {
                let key = ObjectIdentifier(entry.connection)
                if let c = activeConnections.removeValue(forKey: key) {
                    result.append(c)
                }
            }
            return result
        }
        connections.forEach { $0.cancel() }
        cancelRunningCommands(clientId: clientId)

        let pending = lock.withLock { () -> [String] in
            let keys = pendingSessions.filter { $0.value.clientId == clientId }.map(\.key)
            keys.forEach { pendingSessions.removeValue(forKey: $0) }
            return keys
        }
        _ = pending
    }

    // MARK: - HTTP Pairing Server

    private func startPairingServer() {
        pairingServer = HTTPPairingServer { [weak self] request in
            guard let self = self else { return HTTPPairingServer.Response(status: 500) }
            return self.handlePairingRequest(request)
        }
        do {
            try pairingServer?.start(port: Self.pairingPort)
            print("Pairing server started on \(Self.pairingPort)")
        } catch {
            print("Failed to start pairing server: \(error)")
        }
    }

    private nonisolated func handlePairingRequest(_ request: HTTPPairingServer.Request) -> HTTPPairingServer.Response {
        let path = request.path
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()

        switch path {
        case "/pair/hello":
            return handlePairingHello(decoder: decoder, encoder: encoder)

        case "/pair/verify":
            return handlePairingVerify(request: request, decoder: decoder, encoder: encoder)

        default:
            return HTTPPairingServer.Response(status: 404)
        }
    }

    private nonisolated func handlePairingHello(decoder: JSONDecoder,
                                                encoder: JSONEncoder) -> HTTPPairingServer.Response {
        // 极简全局限速，避免有人刷 /pair/hello 覆盖配对并刷通知。
        let now = Date()
        let allowed: Bool = lock.withLock {
            if now.timeIntervalSince(lastHelloAt) < 1.0 { return false }
            lastHelloAt = now
            return true
        }
        guard allowed else { return HTTPPairingServer.Response(status: 429) }

        let codeObj = PairingCode()
        let nonce = KeyDerivation.randomBytes(32)
        let sessionId = UUID().uuidString
        let session = PairingSession(
            codeObj: codeObj,
            serverId: RemoteServerIdentity.serverId,
            nonce: nonce,
            sessionId: sessionId,
            createdAt: now
        )

        lock.withLock {
            // 清掉过期会话，最多保留 8 个并发配对会话。
            pairingSessions = pairingSessions.filter {
                now.timeIntervalSince($0.value.createdAt) <= Self.pairingSessionTTL
            }
            if pairingSessions.count >= 8,
               let oldest = pairingSessions.min(by: { $0.value.createdAt < $1.value.createdAt }) {
                pairingSessions.removeValue(forKey: oldest.key)
            }
            pairingSessions[sessionId] = session
        }

        if now.timeIntervalSince(lastPairingNotificationAt) > 3 {
            lastPairingNotificationAt = now
            notifyPairingCode(codeObj.code)
        }

        let hello = RemotePairingHello(
            serverId: session.serverId,
            nonce: nonce.map { String(format: "%02x", $0) }.joined(),
            supportedCiphers: [AESGCMCipher.cipherId],
            serverName: Host.current().localizedName,
            authVersion: RemoteProtocolV2.version,
            sessionId: sessionId
        )
        guard let data = try? encoder.encode(hello) else {
            return HTTPPairingServer.Response(status: 500)
        }
        return HTTPPairingServer.Response(status: 200, body: data)
    }

    private nonisolated func handlePairingVerify(request: HTTPPairingServer.Request,
                                                 decoder: JSONDecoder,
                                                 encoder: JSONEncoder) -> HTTPPairingServer.Response {
        guard let verifyReq = try? decoder.decode(RemotePairingVerifyRequest.self, from: request.body) else {
            return HTTPPairingServer.Response(status: 400)
        }

        let now = Date()
        let session: PairingSession? = lock.withLock {
            if let id = verifyReq.sessionId, let exact = pairingSessions[id] {
                return exact
            }
            return pairingSessions.values.max(by: { $0.createdAt < $1.createdAt })
        }
        guard let session else { return HTTPPairingServer.Response(status: 400) }
        guard now.timeIntervalSince(session.createdAt) <= Self.pairingSessionTTL else {
            _ = lock.withLock { pairingSessions.removeValue(forKey: session.sessionId) }
            return HTTPPairingServer.Response(status: 400)
        }
        if session.codeObj.isLocked { return HTTPPairingServer.Response(status: 429) }
        if session.codeObj.isConsumed { return HTTPPairingServer.Response(status: 400) }

        let pairKey = PairingHandshake.derivePairKey(
            code: session.codeObj.code,
            serverId: session.serverId,
            nonce: session.nonce
        )
        let proof = Data(hexString: verifyReq.proof)
        guard !proof.isEmpty,
              PairingHandshake.verifyProof(pairKey: pairKey, nonce: session.nonce, proof: proof) else {
            _ = try? session.codeObj.verify("__invalid_trigger__")
            print("[Server] Invalid pairing proof")
            return HTTPPairingServer.Response(status: 401)
        }

        // 成功：标记 consumed 并立刻移除会话，防止重放。
        _ = try? session.codeObj.verify(session.codeObj.code)
        _ = lock.withLock { pairingSessions.removeValue(forKey: session.sessionId) }

        let token = PairingToken.generate(deviceName: verifyReq.deviceName)
        let clientId = RemoteAuthV2.clientId(from: token.rawValue)
        let authKey = RemoteAuthV2.authKey(from: token.rawValue)
        let clientName = verifyReq.deviceName ?? "Unknown Device"
        let clientRecord = PairedClient(deviceName: clientName, tokenHash: clientId)

        KeychainHelper.shared.saveAuthKey(authKey, forClientId: clientId)
        PairedClientStore.shared.add(clientRecord)
        print("[Server] paired client \(clientName) (\(clientId.prefix(8)))")

        do {
            let response = try RemotePairingEncryptedResponse.wrap(
                token: token.rawValue,
                deviceId: session.serverId,
                pairKey: pairKey,
                nonce: session.nonce
            )
            let data = try encoder.encode(response)
            return HTTPPairingServer.Response(status: 200, body: data)
        } catch {
            print("[Server] failed to wrap pairing response: \(error)")
            return HTTPPairingServer.Response(status: 500)
        }
    }

    private nonisolated func notifyPairingCode(_ code: String) {
        Task { @MainActor in
            NotificationCenter.default.post(
                name: NSNotification.Name("ShowRemotePairingCode"),
                object: code
            )
        }
        Task {
            let delivered = await RemotePairingNotifier.notifyPairingCode(code)
            if !delivered {
                await MainActor.run {
                    (NSApp.delegate as? AppDelegate)?.presentPairingCodeInApp(code)
                }
            }
        }
    }

    // MARK: - WebSocket Server

    private func startWebSocketServer() {
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        if let ipOptions = params.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ipOptions.version = .any
        }
        let wsOptions = NWProtocolWebSocket.Options()
        wsOptions.autoReplyPing = true
        params.defaultProtocolStack.applicationProtocols.insert(wsOptions, at: 0)
        params.includePeerToPeer = true

        do {
            guard let port = NWEndpoint.Port(rawValue: Self.webSocketPort) else {
                print("Invalid WebSocket port: \(Self.webSocketPort)")
                return
            }
            let listener = try NWListener(using: params, on: port)

            let serviceName = Self.bonjourServiceName
            listener.service = NWListener.Service(
                name: serviceName,
                type: "_runprocess._tcp",
                domain: nil,
                txtRecord: NWTXTRecord([
                    "version": "\(RemoteProtocolV2.version)",
                    "name": serviceName,
                    "serverId": RemoteServerIdentity.serverId
                ])
            )

            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    print("WebSocket listener ready on port \(listener.port?.rawValue ?? 0)")
                    RemoteDebugLog.write("listener ready \(listener.port?.rawValue ?? 0)")
                case .waiting(let error):
                    print("WebSocket listener waiting: \(error)")
                case .failed(let error):
                    print("WebSocket listener failed: \(error)")
                    RemoteDebugLog.write("listener failed \(error)")
                case .cancelled:
                    print("WebSocket listener cancelled")
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.handleNewConnection(connection)
            }
            listener.start(queue: .global())
            self.wsListener = listener
        } catch {
            print("Failed to start WebSocket server: \(error)")
        }
    }

    // MARK: - 新连接

    private nonisolated func handleNewConnection(_ connection: NWConnection) {
        let clientIP = extractIP(from: connection.endpoint)
        print("[Server] new connection from \(clientIP) (\(connection.endpoint))")
        RemoteDebugLog.write("new connection \(clientIP)")

        lock.withLock { activeConnections[ObjectIdentifier(connection)] = connection }

        let transport = NWTransport(connection: connection)
        let serverNonce = KeyDerivation.randomBytes(32)

        final class BindBox: @unchecked Sendable {
            var bound = false
            let lock = NSLock()
        }
        let bindBox = BindBox()

        transport.onStateChange = { [weak self] state in
            if case .closed = state {
                self?.removeConnection(connection)
            }
        }

        transport.onReceive = { [weak self] data in
            guard let self = self else { return }
            RemoteDebugLog.write("plain packet len=\(data.count) from \(clientIP)")

            bindBox.lock.lock()
            let alreadyBound = bindBox.bound
            bindBox.lock.unlock()
            if alreadyBound { return }

            if let clientId = self.tryBindPendingSecure(
                data,
                transport: transport,
                connection: connection,
                clientIP: clientIP
            ) {
                bindBox.lock.lock(); bindBox.bound = true; bindBox.lock.unlock()
                print("[Server] secure connection bound for \(clientId.prefix(8))")
                RemoteDebugLog.write("bound \(clientId.prefix(8))")
                return
            }

            do {
                let msg = try MessageCodec.decodeClient(data)
                guard case .custom(let type, let payload) = msg,
                      type == RemoteProtocolV2.customAuthType else {
                    print("[Server] first packet is not client-auth-v2, ignoring")
                    return
                }

                struct AuthPayload: Codable {
                    let clientId: String
                    let clientNonce: String
                    let proof: String
                }
                RemoteDebugLog.write("auth packet \(clientIP)")
                let auth = try JSONDecoder().decode(AuthPayload.self, from: payload)
                guard let record = PairedClientStore.shared.verify(clientId: auth.clientId),
                      let authKey = KeychainHelper.shared.getAuthKey(forClientId: auth.clientId) else {
                    self.sendPlainAuthError(transport: transport, message: "unknown-client")
                    return
                }

                let clientNonce = Data(hexString: auth.clientNonce)
                let proof = Data(hexString: auth.proof)
                let proofOK = RemoteAuthV2.verify(
                    proof: proof,
                    authKey: authKey,
                    clientNonce: clientNonce,
                    serverNonce: serverNonce
                )
                RemoteDebugLog.write("auth proof \(proofOK) \(clientIP)")
                guard proofOK else {
                    print("[Server] invalid client proof for \(auth.clientId.prefix(8))")
                    self.sendPlainAuthError(transport: transport, message: "bad-proof")
                    return
                }

                let sessionKey = RemoteAuthV2.sessionKey(
                    authKey: authKey,
                    clientNonce: clientNonce,
                    serverNonce: serverNonce
                )
                let cipher = try AESGCMCipher(key: sessionKey)

                self.lock.withLock {
                    self.pendingSessions[auth.clientId] = PendingSession(
                        cipher: cipher,
                        clientId: auth.clientId,
                        createdAt: Date(),
                        clientIP: clientIP
                    )
                }
                PairedClientStore.shared.updateLastSeen(clientId: record.tokenHash, ip: clientIP)

                Task {
                    // 明确告诉客户端认证通过。连接不关闭：客户端会在同一条
                    // WebSocket 上升级成加密通道，并发送 client-hello 完成绑定。
                    if let ok = try? MessageCodec.encode(
                        ClientMessage.custom(type: "auth-ok", payload: Data())
                    ) {
                        try? await transport.send(ok)
                        RemoteDebugLog.write("auth-ok sent \(clientIP)")
                    }
                }
            } catch {
                print("[Server] first packet rejected: \(error)")
                connection.cancel()
            }
        }

        Task {
            do {
                try await transport.connect()
                RemoteDebugLog.write("transport connect ok \(clientIP)")
            } catch {
                RemoteDebugLog.write("transport connect failed \(clientIP) \(error)")
                return
            }
            let challenge: [String: Any] = [
                "serverNonce": serverNonce.map { String(format: "%02x", $0) }.joined(),
                "cipherId": AESGCMCipher.cipherId,
                "authVersion": RemoteProtocolV2.version,
                "serverId": RemoteServerIdentity.serverId
            ]
            if let data = try? JSONSerialization.data(withJSONObject: challenge) {
                let msg = ClientMessage.custom(type: "server-challenge", payload: data)
                if let encoded = try? MessageCodec.encode(msg) {
                    try? await transport.send(encoded)
                    RemoteDebugLog.write("challenge sent \(clientIP)")
                }
            }
        }
    }

    private nonisolated func sendPlainAuthError(transport: NWTransport, message: String) {
        Task {
            let payload = Data(#"{"error":"\#(message)"}"#.utf8)
            if let encoded = try? MessageCodec.encode(
                ClientMessage.custom(type: "auth-error", payload: payload)
            ) {
                try? await transport.send(encoded)
            }
            transport.close()
        }
    }

    private nonisolated func removeConnection(_ connection: NWConnection) {
        let clientId: String? = lock.withLock {
            let entry = activeChannels.first { $0.connection === connection }
            activeChannels.removeAll { $0.connection === connection }
            activeConnections.removeValue(forKey: ObjectIdentifier(connection))
            return entry?.clientId
        }
        // 连接异常断开时不能让远端命令继续变成孤儿进程。
        if let clientId { cancelRunningCommands(clientId: clientId) }
    }

    private nonisolated func tryBindPendingSecure(_ data: Data,
                                                  transport: NWTransport,
                                                  connection: NWConnection,
                                                  clientIP: String) -> String? {
        let snapshot: [String: PendingSession] = lock.withLock {
            let now = Date()
            for (k, v) in pendingSessions where now.timeIntervalSince(v.createdAt) > Self.pendingSessionTTL {
                pendingSessions.removeValue(forKey: k)
            }
            return pendingSessions
        }

        guard !snapshot.isEmpty, data.count >= Frame.headerSize else { return nil }
        let bytes = [UInt8](data.prefix(Frame.headerSize))
        let seq = UInt32(bytes[4]) << 24 | UInt32(bytes[5]) << 16 | UInt32(bytes[6]) << 8 | UInt32(bytes[7])
        let length = UInt32(bytes[8]) << 24 | UInt32(bytes[9]) << 16 | UInt32(bytes[10]) << 8 | UInt32(bytes[11])

        guard length <= UInt32(Frame.maxPayloadSize), data.count >= Frame.headerSize + Int(length) else {
            return nil
        }

        let payloadStart = data.index(data.startIndex, offsetBy: Frame.headerSize)
        let payloadEnd = data.index(payloadStart, offsetBy: Int(length))
        let payload = data[payloadStart..<payloadEnd]
        let headerData = data.prefix(8)
        let nonce = KeyDerivation.nonce(from: seq)

        for (clientId, session) in snapshot {
            guard session.clientIP == clientIP else { continue }
            guard let plaintext = try? session.cipher.open(Data(payload), nonce: nonce, aad: headerData),
                  let msg = try? MessageCodec.decodeClient(plaintext),
                  case .custom(let type, _) = msg,
                  type == "client-hello" else {
                continue
            }
            // 绑定成功后立刻删除，首帧重放不能再次建链。
            _ = lock.withLock { pendingSessions.removeValue(forKey: clientId) }

            let secureChannel = SecureChannel(
                transport: transport,
                cipher: session.cipher,
                cipherId: AESGCMCipher.cipherId,
                isClient: false
            )
            setupChannel(
                secureChannel,
                clientId: clientId,
                connection: connection,
                ip: clientIP
            )
            return clientId
        }
        return nil
    }



    private nonisolated func setupChannel(_ channel: SecureChannel,
                                          clientId: String,
                                          connection: NWConnection,
                                          ip: String) {
        lock.withLock {
            activeChannels.append(ActiveChannel(
                channel: channel,
                clientId: clientId,
                connection: connection,
                ip: ip
            ))
        }

        Task {
            await channel.setOnClientMessage { [weak self] msg in
                guard let self = self else { return }
                switch msg {
                case .exec(let id, let cmd, _):
                    if let reason = RemoteAccessPolicyStore.shared.validate(
                        command: cmd, capability: .execCommand) {
                        Task { try? await channel.send(.error(id: id, message: reason)) }
                        return
                    }
                    self.executeCommandCore(
                        command: cmd,
                        displayCommand: cmd,
                        id: id,
                        timeout: 600,
                        clientId: clientId,
                        channel: channel,
                        kind: "command",
                        usePTY: false
                    )

                case .custom(let type, let payload) where type == RemoteProtocolV2.execType:
                    guard let req = try? JSONDecoder().decode(RemoteExecPayload.self, from: payload) else {
                        Task { try? await channel.send(.error(id: nil, message: "invalid exec-v2 payload")) }
                        return
                    }
                    self.handleRequest(req, clientId: clientId, ip: ip, channel: channel)

                case .custom(let type, let payload) where type == "pty-input"
                    || type == "pty-resize" || type == "pty-interactive":
                    self.handlePTYControl(type: type, payload: payload, clientId: clientId)

                case .cancel(let id):
                    self.cancelRunningCommand(id: id)

                case .ping(let timestamp):
                    Task { try? await channel.send(.pong(timestamp: timestamp)) }

                default:
                    break
                }
            }

            await channel.setOnError { [weak self] error in
                guard let self = self else { return }
                print("[Server] channel error: \(error)")
                self.dropChannel(channel, clientId: clientId)
            }
            await channel.start()
            let ready: ServerMessage = .custom(type: "secure-ready", payload: Data())
            try? await channel.send(ready)
        }
    }

    private nonisolated func handlePTYControl(type: String, payload: Data, clientId: String) {
        let decoder = JSONDecoder()
        switch type {
        case "pty-input":
            guard let req = try? decoder.decode(RemotePTYInputPayload.self, from: payload) else { return }
            routePTYControl(.input(req.data), id: req.id, clientId: clientId)
        case "pty-resize":
            guard let req = try? decoder.decode(RemotePTYResizePayload.self, from: payload),
                  req.cols > 0, req.rows > 0 else { return }
            routePTYControl(.resize(cols: req.cols, rows: req.rows), id: req.id, clientId: clientId)
        case "pty-interactive":
            guard let req = try? decoder.decode(RemotePTYInteractivePayload.self, from: payload) else { return }
            routePTYControl(.interactive, id: req.id, clientId: clientId)
        default:
            break
        }
    }

    /// 控制消息可能比 exec-v2 对应的命令更早到达（终端一出现就会发 resize）。
    /// 此时先记下来，等命令注册后再按顺序应用。
    private nonisolated func routePTYControl(_ action: PTYControlAction,
                                             id: String,
                                             clientId: String) {
        let running: RunningCommand? = lock.withLock {
            if let running = runningCommands[id] {
                return running.clientId == clientId ? running : nil
            }

            let cutoff = Date().addingTimeInterval(-10)
            pendingPTYControls = pendingPTYControls.filter { $0.value.createdAt >= cutoff }

            if var pending = pendingPTYControls[id] {
                guard pending.clientId == clientId else { return nil }
                if case .input(let data) = action {
                    let queuedBytes = pending.actions.reduce(0) { total, existing in
                        if case .input(let queued) = existing { return total + queued.count }
                        return total
                    }
                    guard queuedBytes + data.count <= 64 * 1024 else { return nil }
                }
                pending.actions.append(action)
                pendingPTYControls[id] = pending
            } else {
                pendingPTYControls[id] = PendingPTYControl(clientId: clientId, action: action)
                if pendingPTYControls.count > 128 {
                    let oldest = pendingPTYControls.min { $0.value.createdAt < $1.value.createdAt }
                    if let oldest { pendingPTYControls.removeValue(forKey: oldest.key) }
                }
            }
            return nil
        }
        running?.applyPTY(action)
    }

    private nonisolated func dropChannel(_ channel: SecureChannel, clientId: String) {
        let connection: NWConnection? = lock.withLock {
            let entry = activeChannels.first { $0.channel === channel }
            activeChannels.removeAll { $0.channel === channel }
            if let entry {
                return activeConnections.removeValue(forKey: ObjectIdentifier(entry.connection))
            }
            return nil
        }
        connection?.cancel()
        cancelRunningCommands(clientId: clientId)
    }

    // MARK: - 请求分发

    private nonisolated func handleRequest(_ req: RemoteExecPayload,
                                           clientId: String,
                                           ip: String,
                                           channel: SecureChannel) {
        switch req.execKind {
        case .command:
            handleCommandRequest(req, clientId: clientId, ip: ip, channel: channel)
        case .sudo:
            // root 命令由客户端拼好，但被控端必须从 base64 里还原出
            // 真正要执行的命令再校验，不能只信客户端给的 validationCommand。
            guard let actual = RemoteCommandComposer.rootPayload(in: req.cmd) else {
                Task { try? await channel.send(.error(
                    id: req.id,
                    message: NSLocalizedString("error.remote.invalid.payload", comment: ""))) }
                return
            }
            if let reason = RemoteAccessPolicyStore.shared.validate(
                command: actual, capability: .sudoCommand) {
                Task { try? await channel.send(.error(id: req.id, message: reason)) }
                return
            }
            if let reason = RemoteAccessPolicyStore.shared.validate(
                command: req.validation, capability: .sudoCommand) {
                Task { try? await channel.send(.error(id: req.id, message: reason)) }
                return
            }
            executeCommandCore(
                command: req.cmd,
                displayCommand: actual,
                id: req.id,
                timeout: req.timeout,
                clientId: clientId,
                channel: channel,
                kind: "sudo",
                usePTY: req.usePTY
            )

        case .workflow:
            handleWorkflowRequest(req, clientId: clientId, ip: ip, channel: channel)
        case .alias:
            handleAliasRequest(req, channel: channel)
        case .history:
            handleHistoryRequest(req, channel: channel)
        case .file:
            handleFileRequest(req, channel: channel)
        }
    }

    private nonisolated func handleCommandRequest(_ req: RemoteExecPayload,
                                                  clientId: String,
                                                  ip: String,
                                                  channel: SecureChannel) {
        var expanded = req.cmd
        var kind = "command"

        if req.shouldResolve,
           let workflow = WorkflowStore.shared.workflow(forCommand: req.cmd) {
            if let reason = RemoteAccessPolicyStore.shared.validate(
                command: req.cmd, capability: .runWorkflow) {
                Task { try? await channel.send(.error(id: req.id, message: reason)) }
                return
            }
            if let reason = RemoteAccessPolicyStore.shared.validate(
                command: workflow.commands, capability: .runWorkflow) {
                Task { try? await channel.send(.error(id: req.id, message: reason)) }
                return
            }
            expanded = workflow.commands
            kind = "workflow"
        } else {
            if req.shouldResolve {
                expanded = AliasStore.shared.expandAlias(in: req.cmd)
            }
            if let reason = RemoteAccessPolicyStore.shared.validate(
                command: req.cmd, capability: .execCommand) {
                Task { try? await channel.send(.error(id: req.id, message: reason)) }
                return
            }
            if expanded != req.cmd,
               let reason = RemoteAccessPolicyStore.shared.validate(
                command: expanded, capability: .execCommand) {
                Task { try? await channel.send(.error(id: req.id, message: reason)) }
                return
            }
        }

        executeCommandCore(
            command: expanded,
            displayCommand: req.cmd,
            id: req.id,
            timeout: req.timeout,
            clientId: clientId,
            channel: channel,
            kind: kind,
            usePTY: req.usePTY
        )
    }

    private nonisolated func handleWorkflowRequest(_ req: RemoteExecPayload,
                                                   clientId: String,
                                                   ip: String,
                                                   channel: SecureChannel) {
        let name = req.name ?? req.cmd
        guard let workflow = WorkflowStore.shared.get(name: name) else {
            Task { try? await channel.send(.error(
                id: req.id,
                message: String(format: NSLocalizedString("error.remote.workflow.missing", comment: ""), name)
            )) }
            return
        }
        if let reason = RemoteAccessPolicyStore.shared.validate(
            command: name, capability: .runWorkflow) {
            Task { try? await channel.send(.error(id: req.id, message: reason)) }
            return
        }
        if let reason = RemoteAccessPolicyStore.shared.validate(
            command: workflow.commands, capability: .runWorkflow) {
            Task { try? await channel.send(.error(id: req.id, message: reason)) }
            return
        }
        executeCommandCore(
            command: workflow.commands,
            displayCommand: name,
            id: req.id,
            timeout: req.timeout,
            clientId: clientId,
            channel: channel,
            kind: "workflow",
            usePTY: req.usePTY
        )
    }

    private nonisolated func handleAliasRequest(_ req: RemoteExecPayload,
                                                channel: SecureChannel) {
        if let reason = RemoteAccessPolicyStore.shared.validate(
            command: req.validation, capability: .modifyAliases) {
            Task { try? await channel.send(.error(id: req.id, message: reason)) }
            return
        }

        let action = (req.action ?? "list").lowercased()
        let reply: String
        switch action {
        case "list", "listall":
            reply = AliasStore.shared.aliases.map { "\($0.name)\t\($0.expansion)" }.joined(separator: "\n")
        case "add":
            guard let name = req.name, let value = req.value,
                  !name.isEmpty, !value.isEmpty, !name.contains(" ") else {
                Task { try? await channel.send(.error(
                    id: req.id,
                    message: NSLocalizedString("error.remote.alias.usage", comment: ""))) }
                return
            }
            AliasStore.shared.add(CommandAlias(name: name, expansion: value))
            reply = "ok"
        case "remove":
            guard let name = req.name, !name.isEmpty else {
                Task { try? await channel.send(.error(
                    id: req.id,
                    message: NSLocalizedString("error.remote.alias.usage", comment: ""))) }
                return
            }
            AliasStore.shared.remove(name: name)
            reply = "ok"
        default:
            Task { try? await channel.send(.error(
                id: req.id,
                message: String(format: NSLocalizedString("error.remote.alias.unknown", comment: ""), action))) }
            return
        }

        Task {
            try? await channel.send(.output(id: req.id, stream: .stdout, data: Data((reply + "\n").utf8)))
            try? await channel.send(.done(id: req.id, exit: 0, cwd: "/"))
        }
    }

    private nonisolated func handleHistoryRequest(_ req: RemoteExecPayload,
                                                  channel: SecureChannel) {
        let action = (req.action ?? "list").lowercased()
        let capability: RemoteCapability = (action == "clear") ? .modifyHistory : .readHistory
        if let reason = RemoteAccessPolicyStore.shared.validate(
            command: req.query ?? "", capability: capability) {
            Task { try? await channel.send(.error(id: req.id, message: reason)) }
            return
        }

        let items: [RemoteHistoryItem]
        switch action {
        case "list":
            let limit = max(0, min(req.limit ?? 50, 500))
            items = CommandHistory.shared.getAll()
                .sorted { $0.lastUsed > $1.lastUsed }
                .prefix(limit)
                .map { RemoteHistoryItem(command: $0.command, count: $0.count, lastUsed: $0.lastUsed) }
        case "search":
            let limit = max(0, min(req.limit ?? 20, 200))
            items = CommandHistory.shared.search(req.query ?? "")
                .prefix(limit)
                .map { RemoteHistoryItem(command: $0.command, count: $0.count, lastUsed: $0.lastUsed) }
        case "clear":
            CommandHistory.shared.clearAll()
            items = []
        default:
            Task { try? await channel.send(.error(
                id: req.id,
                message: String(format: NSLocalizedString("error.remote.history.unknown", comment: ""), action))) }
            return
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = (try? encoder.encode(items)) ?? Data("[]".utf8)
        Task {
            try? await channel.send(.output(id: req.id, stream: .stdout, data: data))
            try? await channel.send(.done(id: req.id, exit: 0, cwd: "/"))
        }
    }

    private nonisolated func handleFileRequest(_ req: RemoteExecPayload,
                                               channel: SecureChannel) {
        if let reason = RemoteAccessPolicyStore.shared.validate(
            command: req.validation, capability: .fileAccess) {
            Task { try? await channel.send(.error(id: req.id, message: reason)) }
            return
        }

        let action = (req.action ?? "list").lowercased()
        let rawPath = req.name ?? ""
        let path = (rawPath as NSString).expandingTildeInPath
        let maxBytes = AppEnvironment.storedInt(
            AppEnvironment.developerRemoteFileMaxMBKey, default: 8, range: 1...100
        ) * 1024 * 1024

        switch action {
        case "read":
            do {
                let attrs = try FileManager.default.attributesOfItem(atPath: path)
                let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
                guard size <= maxBytes else {
                    Task { try? await channel.send(.error(
                        id: req.id,
                        message: NSLocalizedString("error.remote.file.too.large", comment: ""))) }
                    return
                }
                let data = try Data(contentsOf: URL(fileURLWithPath: path))
                Task {
                    try? await channel.send(.output(id: req.id, stream: .stdout, data: data))
                    try? await channel.send(.done(id: req.id, exit: 0, cwd: "/"))
                }
            } catch {
                Task { try? await channel.send(.error(id: req.id, message: error.localizedDescription)) }
            }
        case "write":
            guard let content = req.value else {
                Task { try? await channel.send(.error(
                    id: req.id,
                    message: NSLocalizedString("error.remote.file.usage", comment: ""))) }
                return
            }
            do {
                try Data(content.utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
                Task {
                    try? await channel.send(.output(id: req.id, stream: .stdout, data: Data("ok\n".utf8)))
                    try? await channel.send(.done(id: req.id, exit: 0, cwd: "/"))
                }
            } catch {
                Task { try? await channel.send(.error(id: req.id, message: error.localizedDescription)) }
            }
        case "list":
            do {
                let entries = try FileManager.default.contentsOfDirectory(atPath: path).sorted()
                let data = Data((entries.joined(separator: "\n") + "\n").utf8)
                Task {
                    try? await channel.send(.output(id: req.id, stream: .stdout, data: data))
                    try? await channel.send(.done(id: req.id, exit: 0, cwd: "/"))
                }
            } catch {
                Task { try? await channel.send(.error(id: req.id, message: error.localizedDescription)) }
            }
        default:
            Task { try? await channel.send(.error(
                id: req.id,
                message: String(format: NSLocalizedString("error.remote.file.unknown", comment: ""), action))) }
        }
    }

    // MARK: - 执行核心

    private nonisolated func executeCommandCore(command: String,
                                                displayCommand: String,
                                                id: String,
                                                timeout: TimeInterval,
                                                clientId: String,
                                                channel: SecureChannel,
                                                kind: String,
                                                usePTY: Bool? = nil) {
        // 每个命令都在 MainActor 上现取一次被控端设置，保证工作目录 /
        // 自定义 PATH 改了之后下一条远程命令立刻生效（PATH 不写 UserDefaults）。
        Task { @MainActor [weak self] in
            guard let self else { return }
            let env = RemoteExecutionEnvironment.current()
            self.runCommandCore(
                command: command,
                displayCommand: displayCommand,
                id: id,
                timeout: timeout,
                clientId: clientId,
                channel: channel,
                kind: kind,
                usePTY: usePTY ?? env.ptyEnabled,
                environment: env
            )
        }
    }

    private nonisolated func runCommandCore(command: String,
                                            displayCommand: String,
                                            id: String,
                                            timeout: TimeInterval,
                                            clientId: String,
                                            channel: SecureChannel,
                                            kind: String,
                                            usePTY: Bool,
                                            environment: RemoteExecutionEnvironment) {
        DispatchQueue.global().async { [weak self] in
            guard let self = self else { return }

            let env = environment
            if usePTY {
                self.runPTYCommandCore(
                    command: command,
                    displayCommand: displayCommand,
                    id: id,
                    timeout: timeout,
                    clientId: clientId,
                    channel: channel,
                    kind: kind,
                    environment: env
                )
                return
            }

            let effectiveTimeout = max(1, min(timeout, env.maxTimeout))

            let task = Process()
            let outPipe = Pipe()
            let errPipe = Pipe()
            task.executableURL = URL(fileURLWithPath: env.shellPath)
            task.currentDirectoryURL = URL(fileURLWithPath: env.workingDirectory)
            task.arguments = ["-l", "-c", env.script(for: command)]
            task.standardOutput = outPipe
            task.standardError = errPipe

            let running = RunningCommand(process: task, clientId: clientId)
            self.lock.withLock { self.runningCommands[id] = running }

            CommandHistory.shared.record(displayCommand)

            let append: (Data, ServerMessage.Stream) -> Void = { data, stream in
                guard !data.isEmpty else { return }
                let allowed = running.append(data.count)
                if allowed {
                    Task { try? await channel.send(.output(id: id, stream: stream, data: data)) }
                } else if running.markTruncationReported() {
                    Task { try? await channel.send(.output(
                        id: id,
                        stream: .stderr,
                        data: Data("\n[output truncated]\n".utf8)
                    )) }
                    Self.killProcessGroup(task)
                }
            }

            outPipe.fileHandleForReading.readabilityHandler = { handle in
                append(handle.availableData, .stdout)
            }
            errPipe.fileHandleForReading.readabilityHandler = { handle in
                append(handle.availableData, .stderr)
            }

            let started = Date()
            task.terminationHandler = { [weak self] proc in
                guard let self = self else { return }
                running.cancelTimeout()
                outPipe.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil

                let outTail = outPipe.fileHandleForReading.readDataToEndOfFile()
                let errTail = errPipe.fileHandleForReading.readDataToEndOfFile()
                if !outTail.isEmpty { append(outTail, .stdout) }
                if !errTail.isEmpty { append(errTail, .stderr) }

                let wasCancelled = running.isCancelled
                let wasTimedOut = running.isTimedOut
                let exit: Int32 = wasCancelled ? 130 : (wasTimedOut ? 124 : proc.terminationStatus)

                _ = self.lock.withLock { self.runningCommands.removeValue(forKey: id) }

                if wasCancelled {
                    Task { try? await channel.send(.error(
                        id: id,
                        message: NSLocalizedString("output.cancelled", comment: ""))) }
                } else if wasTimedOut {
                    Task { try? await channel.send(.error(
                        id: id,
                        message: NSLocalizedString("error.remote.timeout", comment: ""))) }
                } else {
                    Task { try? await channel.send(.done(id: id, exit: exit, cwd: "/")) }
                }

                RemoteAuditLog.shared.record(RemoteAuditEntry(
                    id: UUID().uuidString,
                    date: Date(),
                    clientId: clientId,
                    deviceName: PairedClientStore.shared.verify(clientId: clientId)?.deviceName ?? "Unknown",
                    ip: self.ip(for: clientId),
                    kind: kind,
                    command: displayCommand,
                    exitCode: Int(exit),
                    duration: Date().timeIntervalSince(started),
                    cancelled: wasCancelled,
                    truncated: running.isTruncated
                ))
            }

            do {
                try task.run()
                let pid = task.processIdentifier
                if pid > 0 { _ = setpgid(pid, pid) }
            } catch {
                _ = self.lock.withLock { self.runningCommands.removeValue(forKey: id) }
                Task { try? await channel.send(.error(id: id, message: error.localizedDescription)) }
                return
            }

            let work = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                running.markTimedOut()
                self.stop(running)
                _ = self
            }
            running.setTimeoutWork(work)
            DispatchQueue.global().asyncAfter(
                deadline: .now() + effectiveTimeout,
                execute: work
            )
        }
    }

    /// 在伪终端中执行远程命令：输出按原始字节流回传给控制端，
    /// 控制端通过 pty-input / pty-resize 消息把键盘和窗口大小送回来。
    private nonisolated func runPTYCommandCore(command: String,
                                               displayCommand: String,
                                               id: String,
                                               timeout: TimeInterval,
                                               clientId: String,
                                               channel: SecureChannel,
                                               kind: String,
                                               environment: RemoteExecutionEnvironment) {
        let env = environment
        // timeout <= 0 表示交互式命令，不做被控端超时。
        let effectiveTimeout: TimeInterval = timeout <= 0
            ? 0
            : max(1, min(timeout, env.maxTimeout))

        let running = RunningCommand(ptyClientId: clientId)
        let pendingActions: [PTYControlAction] = self.lock.withLock {
            self.runningCommands[id] = running
            guard let pending = pendingPTYControls[id], pending.clientId == clientId else {
                return []
            }
            self.pendingPTYControls.removeValue(forKey: id)
            for action in pending.actions {
                running.applyPTY(action)
            }
            return pending.actions
        }
        var initialCols = AppEnvironment.storedInt(
            AppEnvironment.developerPTYColsKey, default: 80, range: 20...300
        )
        var initialRows = AppEnvironment.storedInt(
            AppEnvironment.developerPTYRowsKey, default: 24, range: 5...100
        )
        for action in pendingActions {
            if case .resize(let cols, let rows) = action {
                initialCols = cols
                initialRows = rows
            }
        }

        CommandHistory.shared.record(displayCommand)
        let started = Date()
        let sender = OrderedServerSender(channel: channel)

        let execution = PTYCommandRunner.shared.execute(
            command,
            shellPath: env.shellPath,
            workingDirectory: env.workingDirectory,
            extraPath: env.extraPath,
            initialCols: initialCols,
            initialRows: initialRows,
            timeout: 0,
            onOutput: nil,
            onData: { [weak self] data in
                guard let self else { return }
                guard !data.isEmpty else { return }
                let allowed = running.append(data.count)
                if allowed {
                    sender.send(.output(id: id, stream: .stdout, data: data))
                } else if running.markTruncationReported() {
                    sender.send(.output(
                        id: id,
                        stream: .stderr,
                        data: Data("\n[output truncated]\n".utf8)
                    ))
                    self.stop(running)
                }
            },
            completion: { [weak self] result in
                guard let self else { return }
                running.cancelTimeout()
                running.markFinished()
                self.lock.withLock {
                    self.runningCommands.removeValue(forKey: id)
                    self.pendingPTYControls.removeValue(forKey: id)
                }

                let wasCancelled = running.isCancelled
                let wasTimedOut = running.isTimedOut
                let exit: Int32
                let errorMessage: String?
                switch result {
                case .success:
                    exit = 0
                    errorMessage = nil
                case .failure(let error):
                    let nsError = error as NSError
                    if wasCancelled {
                        exit = 130
                        errorMessage = NSLocalizedString("output.cancelled", comment: "")
                    } else if wasTimedOut {
                        exit = 124
                        errorMessage = NSLocalizedString("error.remote.timeout", comment: "")
                    } else if nsError.domain == "RunProcess", nsError.code > 0 {
                        exit = Int32(nsError.code)
                        errorMessage = nil
                    } else {
                        exit = 1
                        errorMessage = nsError.localizedDescription
                    }
                }

                if wasCancelled {
                    sender.send(.error(
                        id: id,
                        message: NSLocalizedString("output.cancelled", comment: "")))
                } else if wasTimedOut {
                    sender.send(.error(
                        id: id,
                        message: NSLocalizedString("error.remote.timeout", comment: "")))
                } else if let errorMessage {
                    sender.send(.error(id: id, message: errorMessage))
                } else {
                    sender.send(.done(id: id, exit: exit, cwd: "/"))
                }

                RemoteAuditLog.shared.record(RemoteAuditEntry(
                    id: UUID().uuidString,
                    date: Date(),
                    clientId: clientId,
                    deviceName: PairedClientStore.shared.verify(clientId: clientId)?.deviceName ?? "Unknown",
                    ip: self.ip(for: clientId),
                    kind: kind,
                    command: displayCommand,
                    exitCode: Int(exit),
                    duration: Date().timeIntervalSince(started),
                    cancelled: wasCancelled,
                    truncated: running.isTruncated
                ))
            }
        )
        running.attachPTY(execution)
        if running.isCancelled {
            self.stop(running)
            return
        }
        guard effectiveTimeout > 0, !running.isFinished else { return }
        let work = DispatchWorkItem { [weak self, weak running] in
            guard let self, let running else { return }
            running.markTimedOut()
            self.stop(running)
        }
        running.setTimeoutWork(work)
        DispatchQueue.global().asyncAfter(
            deadline: .now() + effectiveTimeout,
            execute: work
        )
    }

    private nonisolated func cancelRunningCommand(id: String) {
        let running: RunningCommand? = lock.withLock { runningCommands[id] }
        running?.markCancelled()
        if let running { stop(running) }
    }

    private nonisolated func cancelRunningCommands(clientId: String) {
        let commands: [RunningCommand] = lock.withLock {
            runningCommands.filter { $0.value.clientId == clientId }.map(\.value)
        }
        commands.forEach {
            $0.markCancelled()
            stop($0)
        }
    }

    private nonisolated func cancelAllRunningCommands() {
        let commands: [RunningCommand] = lock.withLock {
            let values = Array(runningCommands.values)
            runningCommands.removeAll()
            return values
        }
        commands.forEach {
            $0.markCancelled()
            stop($0)
        }
    }

    private nonisolated func stop(_ running: RunningCommand) {
        let (process, pty) = running.cancelTargets()
        if let pty { PTYCommandRunner.shared.cancel(pty) }
        if let process { Self.killProcessGroup(process) }
    }

    private nonisolated func ip(for clientId: String) -> String {
        lock.withLock {
            activeChannels.first { $0.clientId == clientId }?.ip ?? "unknown"
        }
    }

    private nonisolated static func killProcessGroup(_ task: Process) {
        let pid = task.processIdentifier
        if pid > 0 {
            kill(-pid, SIGTERM)
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) {
                kill(-pid, SIGKILL)
            }
        } else if task.isRunning {
            task.terminate()
        }
    }

    // MARK: - Helpers

    private nonisolated func extractIP(from endpoint: NWEndpoint) -> String {
        switch endpoint {
        case .hostPort(let host, _):
            return "\(host)"
        default:
            return "unknown"
        }
    }
}
