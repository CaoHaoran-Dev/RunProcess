//
//  RemoteConnectionManager.swift
//  RunProcess
//
//  Created by Haoran on 2026/11/7.
//
//  一条连接完成「挑战 → 认证 → 加密通道」，不再认证完再开第二条连接。
//  这既减少握手开销，也避免二手连接上挑战包/首帧的竞态。
//

import Foundation
import RemoteLinkKit
import RemoteProcessProtocol

final class RemoteConnectionManager {
    static let shared = RemoteConnectionManager()

    private var activeTransports: [ObjectIdentifier: URLSessionTransport] = [:]
    private var activeTransportHosts: [ObjectIdentifier: String] = [:]
    private var hostTransports: [String: URLSessionTransport] = [:]

    private let lock = NSLock()

    private init() {}

    /// 建立并完成认证，返回一个尚未 start 的 SecureChannel。
    /// 回调由 RemoteClient 安装后再 start，避免首帧早于 handler。
    func makeChannel(for host: RemoteHost) async throws -> SecureChannel {
        guard let token = KeychainHelper.shared.getToken(for: host.storageId)
                ?? KeychainHelper.shared.getToken(for: host.id) else {
            throw RemoteExecError.server(
                NSLocalizedString("error.remote.missing.token", comment: ""))
        }

        let endpointHost = HostAddress.formattedForURL(host.host)
        let config = ConnectionConfig(
            host: endpointHost,
            port: host.port,
            pairingPort: host.pairingPort,
            scheme: .ws,
            connectTimeout: 10
        )

        print("🔌 [Remote] connect+auth ws://\(endpointHost):\(host.port)")
        let transport = URLSessionTransport(
            config: config,
            transform: PassthroughTransform(),
            reconnectPolicy: ReconnectPolicy()
        )

        // 先装接收缓冲，再 connect：challenge 可能在 connect 返回前到达。
        let pipe = ReceivePipe()
        transport.onReceive = { data in pipe.receive(data) }

        do {
            try await transport.connect()
            RemoteDebugLog.write("connect ok \(host.host):\(host.port)")
        } catch {
            transport.close()
            RemoteDebugLog.write("connect failed \(host.host):\(host.port) \(error)")
            throw RemoteExecError.connection(error.localizedDescription)
        }

        let sessionKeyData: Data
        do {
            sessionKeyData = try await negotiateKey(transport: transport, token: token, pipe: pipe)
        } catch {
            transport.close()
            RemoteDebugLog.write("auth failed \(host.host):\(host.port) \(error)")
            throw (error as? RemoteExecError) ?? RemoteExecError.connection(error.localizedDescription)
        }

        // 认证完成后同一条连接直接升级成加密通道。
        // 这里不要 close transport；后续帧会在同一条 WebSocket 上走。
        let cipher = try AESGCMCipher(key: sessionKeyData)
        let channel = SecureChannel(
            transport: transport,
            cipher: cipher,
            cipherId: AESGCMCipher.cipherId,
            isClient: true
        )

        lock.withLock {
            activeTransports[ObjectIdentifier(channel)] = transport
            activeTransportHosts[ObjectIdentifier(channel)] = host.id
            hostTransports[host.id] = transport
        }
        return channel
    }

    func removeChannel(for hostId: String, channel: SecureChannel) async {
        let key = ObjectIdentifier(channel)
        let transport: URLSessionTransport? = lock.withLock {
            activeTransportHosts.removeValue(forKey: key)
            return activeTransports.removeValue(forKey: key)
        }
        transport?.close()
    }

    func removeChannel(for hostId: String) async {
        let transports: [URLSessionTransport] = lock.withLock {
            var result: [URLSessionTransport] = []
            for (key, host) in activeTransportHosts where host == hostId {
                if let t = activeTransports.removeValue(forKey: key) {
                    result.append(t)
                }
                activeTransportHosts.removeValue(forKey: key)
            }
            if let t = hostTransports.removeValue(forKey: hostId) {
                result.append(t)
            }
            return result
        }
        for transport in transports { transport.close() }
        print("🧹 [Remote] stale transport cleaned for \(hostId)")
    }

    func removeChannel(_ channel: SecureChannel) async {
        let transport: URLSessionTransport? = lock.withLock {
            let key = ObjectIdentifier(channel)
            activeTransportHosts.removeValue(forKey: key)
            return activeTransports.removeValue(forKey: key)
        }
        transport?.close()
    }

    /// 兼容旧调用。现在每条 channel 都重新认证，没有可复用的会话密钥缓存。
    func invalidateSession(for hostId: String) {}

    private func negotiateKey(transport: URLSessionTransport,
                              token: String,
                              pipe: ReceivePipe) async throws -> Data {
        let resumed = ResumedFlag()
        let box = NegotiationBox()

        return try await withCheckedThrowingContinuation { continuation in
            pipe.install { data in
                do {
                    let msg = try MessageCodec.decodeServer(data)
                    guard case .custom(let type, let payload) = msg else { return }

                    switch type {
                    case "server-challenge":
                        guard box.beginAuth() else { return }

                        struct ChallengePayload: Codable {
                            let serverNonce: String
                            let cipherId: UInt16
                            let authVersion: Int?
                            let serverId: String?
                        }
                        let challenge = try JSONDecoder().decode(ChallengePayload.self, from: payload)
                        guard challenge.authVersion == RemoteProtocolV2.version else {
                            throw RemoteProtocolError.versionMismatch
                        }

                        let serverNonce = Data(hexString: challenge.serverNonce)
                        let clientNonce = KeyDerivation.randomBytes(32)
                        let authKey = RemoteAuthV2.authKey(from: token)
                        let clientId = RemoteAuthV2.clientId(from: token)
                        let proof = RemoteAuthV2.proof(
                            authKey: authKey,
                            clientNonce: clientNonce,
                            serverNonce: serverNonce
                        )
                        let sessionKey = RemoteAuthV2.sessionKey(
                            authKey: authKey,
                            clientNonce: clientNonce,
                            serverNonce: serverNonce
                        )
                        box.setSessionKey(sessionKey)

                        struct AuthPayload: Codable {
                            let clientId: String
                            let clientNonce: String
                            let proof: String
                        }
                        let authPayload = try JSONEncoder().encode(AuthPayload(
                            clientId: clientId,
                            clientNonce: clientNonce.map { String(format: "%02x", $0) }.joined(),
                            proof: proof.map { String(format: "%02x", $0) }.joined()
                        ))
                        let authMsg = ClientMessage.custom(
                            type: RemoteProtocolV2.customAuthType,
                            payload: authPayload
                        )
                        let encoded = try MessageCodec.encode(authMsg)

                        Task {
                            do {
                                try await transport.send(encoded)
                                RemoteDebugLog.write("client-auth sent")
                            } catch {
                                if resumed.trySet() { continuation.resume(throwing: error) }
                            }
                        }

                    case "auth-ok":
                        RemoteDebugLog.write("auth-ok received")
                        guard let key = box.sessionKey(), resumed.trySet() else { return }
                        continuation.resume(returning: key)

                    case "auth-error":
                        RemoteDebugLog.write("auth-error received")
                        guard resumed.trySet() else { return }
                        continuation.resume(throwing: RemoteProtocolError.authenticationFailed)

                    default:
                        break
                    }
                } catch {
                    print("❌ [Remote] negotiate failed: \(error)")
                    if resumed.trySet() { continuation.resume(throwing: error) }
                }
            }

            Task {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                if resumed.trySet() {
                    continuation.resume(throwing: RemoteExecError.connection(
                        NSLocalizedString("error.remote.timeout", comment: "")))
                }
            }
        }
    }
}

/// 接收缓冲：允许在真正 handler 安装前先缓存到达的数据。
private nonisolated final class ReceivePipe: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (@Sendable (Data) -> Void)?
    private var buffered: [Data] = []

    func receive(_ data: Data) {
        lock.lock()
        if let handler {
            lock.unlock()
            handler(data)
        } else {
            buffered.append(data)
            lock.unlock()
        }
    }

    func install(_ handler: @escaping @Sendable (Data) -> Void) {
        lock.lock()
        let pending = buffered
        buffered.removeAll()
        self.handler = handler
        lock.unlock()
        pending.forEach(handler)
    }
}

private nonisolated final class NegotiationBox: @unchecked Sendable {
    private let lock = NSLock()
    private var didBegin = false
    private var key: Data?

    func beginAuth() -> Bool {
        lock.withLock {
            if didBegin { return false }
            didBegin = true
            return true
        }
    }

    func setSessionKey(_ key: Data) {
        lock.withLock { self.key = key }
    }

    func sessionKey() -> Data? {
        lock.withLock { key }
    }
}

private nonisolated final class ResumedFlag: @unchecked Sendable {
    private var value = false
    private let lock = NSLock()

    func trySet() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if value { return false }
        value = true
        return true
    }
}
