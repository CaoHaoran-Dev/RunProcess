//
//  PairedClient.swift
//  RunProcess
//
//  Created by Haoran on 2026/11/7.
//


import Foundation
import Yams

nonisolated struct PairedClient: Codable, Identifiable, Equatable {
    /// `tokenHash` 字段保留给旧 YAML 做兼容，现在存的是 clientId
    /// （SHA256(token) hex，仅作索引，不是凭据）。
    var id: String { "\(deviceName)_\(tokenHash.prefix(8))" }
    let deviceName: String
    let tokenHash: String
    let pairedAt: Date
    var lastSeenAt: Date?
    var lastIP: String?

    init(deviceName: String,
         tokenHash: String,
         pairedAt: Date = Date(),
         lastSeenAt: Date? = nil,
         lastIP: String? = nil) {
        self.deviceName = deviceName
        self.tokenHash = tokenHash
        self.pairedAt = pairedAt
        self.lastSeenAt = lastSeenAt
        self.lastIP = lastIP
    }

    var clientId: String { tokenHash }
}

private nonisolated struct PairedClientFile: Codable {
    var clients: [PairedClient]
}

/// 会被 HTTP/WebSocket 回调线程访问，所以不再依赖 MainActor。
nonisolated final class PairedClientStore: @unchecked Sendable {
    static let shared = PairedClientStore()

    private var _clients: [PairedClient] = []
    private let lock = NSLock()
    private let fileURL: URL
    private let queue = DispatchQueue(label: "com.runprocess.pairedclients", qos: .background)

    var clients: [PairedClient] {
        lock.withLock { _clients }
    }

    private init() {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent(AppEnvironment.appSupportFolderName)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("paired_clients.yml")
        load()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let text = try String(contentsOf: fileURL, encoding: .utf8)
            let file = try YAMLDecoder().decode(PairedClientFile.self, from: text)
            lock.withLock { _clients = file.clients }
        } catch {
            print("⚠️ Failed to load paired clients: \(error)")
            lock.withLock { _clients = [] }
        }
    }

    private func save() {
        let file = PairedClientFile(clients: clients)
        let url = fileURL
        queue.async {
            do {
                let encoder = YAMLEncoder()
                encoder.options.indent = 2
                let yaml = try encoder.encode(file)

                let header = """
                # RunProcess Paired Clients
                # 记录连接到当前主机的客户端
                # tokenHash 现在存的是 clientId（SHA256(token)），认证密钥在 Keychain。

                """
                try (header + yaml).write(to: url, atomically: true, encoding: .utf8)
            } catch {
                print("⚠️ Failed to save paired clients: \(error)")
            }
        }
    }

    func add(_ client: PairedClient) {
        lock.withLock {
            if let idx = _clients.firstIndex(where: { $0.tokenHash == client.tokenHash }) {
                _clients[idx] = client
            } else {
                _clients.append(client)
            }
        }
        save()
    }

    func remove(id: String) {
        let removed: PairedClient? = lock.withLock {
            let found = _clients.first { $0.id == id }
            _clients.removeAll { $0.id == id }
            return found
        }
        if let removed {
            KeychainHelper.shared.deleteAuthKey(forClientId: removed.clientId)
            RemoteServerManager.shared.disconnectClient(clientId: removed.clientId)
        }
        save()
    }

    func verify(clientId: String) -> PairedClient? {
        clients.first { $0.tokenHash == clientId }
    }

    func updateLastSeen(clientId: String, ip: String) {
        lock.withLock {
            guard let idx = _clients.firstIndex(where: { $0.tokenHash == clientId }) else { return }
            _clients[idx].lastSeenAt = Date()
            _clients[idx].lastIP = ip
        }
        save()
    }
}
