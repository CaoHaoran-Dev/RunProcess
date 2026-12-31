//
//  RemoteHost.swift
//  RunProcess
//


import Foundation
import Yams

nonisolated struct RemoteHost: Codable, Identifiable, Equatable {
    var id: String { "\(host)#\(port)" }

    var name: String
    var host: String
    var port: Int
    /// 配对 HTTP 端口。默认 52732；允许用户把服务端换到别的配对端口。
    var pairingPort: Int
    /// 配对时拿到的稳定服务端 ID。用它做 Keychain 索引，换 IP 后 token 仍然有效。
    var serverId: String?
    var lastSeenAt: Date?

    /// Keychain 账号：优先 serverId，旧数据回退到地址。
    var storageId: String { serverId ?? id }

    init(name: String,
         host: String,
         port: Int = 52731,
         pairingPort: Int = 52732,
         serverId: String? = nil,
         lastSeenAt: Date? = nil) {
        self.name = name
        self.host = HostAddress.stripPort(host)
        self.port = port
        self.pairingPort = pairingPort
        self.serverId = serverId
        self.lastSeenAt = lastSeenAt
    }

    // 兼容旧 YAML：pairingPort/serverId/lastSeenAt 可能不存在。
    private enum CodingKeys: String, CodingKey {
        case name, host, port, pairingPort, serverId, lastSeenAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        host = try c.decode(String.self, forKey: .host)
        port = try c.decodeIfPresent(Int.self, forKey: .port) ?? 52731
        pairingPort = try c.decodeIfPresent(Int.self, forKey: .pairingPort) ?? 52732
        serverId = try c.decodeIfPresent(String.self, forKey: .serverId)
        lastSeenAt = try c.decodeIfPresent(Date.self, forKey: .lastSeenAt)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(host, forKey: .host)
        try c.encode(port, forKey: .port)
        try c.encode(pairingPort, forKey: .pairingPort)
        try c.encodeIfPresent(serverId, forKey: .serverId)
        try c.encodeIfPresent(lastSeenAt, forKey: .lastSeenAt)
    }
}

private nonisolated struct RemoteHostFile: Codable {
    var hosts: [RemoteHost]
}

extension Notification.Name {
    /// 配对主机增删后发出，状态栏菜单用它刷新列表。
    static let runProcessRemoteHostsDidChange = Notification.Name("RunProcess.remoteHostsDidChange")
}

final class RemoteHostStore {
    static let shared = RemoteHostStore()

    private(set) var hosts: [RemoteHost] = []
    private let fileURL: URL
    private let queue = DispatchQueue(label: "com.runprocess.remotehosts", qos: .background)

    private init() {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent(AppEnvironment.appSupportFolderName)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("remote_hosts.yml")
        load()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let text = try String(contentsOf: fileURL, encoding: .utf8)
            let file = try YAMLDecoder().decode(RemoteHostFile.self, from: text)
            hosts = file.hosts
            migrateLegacyTokensIfNeeded()
        } catch {
            print("⚠️ Failed to load remote hosts: \(error)")
            hosts = []
        }
    }

    /// 旧 id 为 `host:port`，中间版本为 `host#port`，新版本用 serverId。
    /// 把 Keychain token 迁到新账号，保证换 IP / 升级后还能连。
    private func migrateLegacyTokensIfNeeded() {
        for host in hosts {
            let legacyIds = ["\(host.host):\(host.port)", host.id]
            let candidates = legacyIds + [host.storageId]
            guard let token = candidates.compactMap({ KeychainHelper.shared.getToken(for: $0) }).first else {
                continue
            }
            let target = host.storageId
            if KeychainHelper.shared.getToken(for: target) == nil {
                KeychainHelper.shared.saveToken(token, for: target)
                print("🔑 Migrated Keychain token → \(target)")
            }
            for legacy in legacyIds where legacy != target {
                KeychainHelper.shared.deleteToken(for: legacy)
            }
        }
    }

    private func save() {
        let file = RemoteHostFile(hosts: hosts)
        let url = fileURL
        queue.async {
            do {
                let encoder = YAMLEncoder()
                encoder.options.indent = 2
                let yaml = try encoder.encode(file)

                let header = """
                # RunProcess Remote Hosts

                """
                try (header + yaml).write(to: url, atomically: true, encoding: .utf8)
            } catch {
                print("⚠️ Failed to save remote hosts: \(error)")
            }
        }
    }

    func add(_ host: RemoteHost) {
        if let idx = hosts.firstIndex(where: {
            $0.id == host.id || ($0.serverId != nil && $0.serverId == host.serverId)
        }) {
            hosts[idx] = host
        } else {
            hosts.append(host)
        }
        save()
        RemoteClientManager.shared.invalidate(hostId: host.id)
        RemoteConnectionManager.shared.invalidateSession(for: host.id)
        notifyChange()
    }

    func remove(id: String) {
        if let host = hosts.first(where: { $0.id == id }) {
            KeychainHelper.shared.deleteToken(for: host.storageId)
            KeychainHelper.shared.deleteToken(for: host.id)
            KeychainHelper.shared.deleteToken(for: "\(host.host):\(host.port)")
        }
        hosts.removeAll { $0.id == id }
        RemoteClientManager.shared.invalidate(hostId: id)
        RemoteConnectionManager.shared.invalidateSession(for: id)
        save()
        notifyChange()
    }

    private func notifyChange() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .runProcessRemoteHostsDidChange, object: nil)
        }
    }

    func get(id: String) -> RemoteHost? {
        hosts.first { $0.id == id }
    }

    func touch(id: String) {
        guard let idx = hosts.firstIndex(where: { $0.id == id }) else { return }
        hosts[idx].lastSeenAt = Date()
        save()
    }
}
