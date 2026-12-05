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

    init(name: String, host: String, port: Int = 52731) {
        self.name = name
        self.host = HostAddress.stripPort(host)
        self.port = port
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
            print("⚠️ 加载 RemoteHost 失败: \(error)")
            hosts = []
        }
    }

    /// 旧 id 为 `host:port`，新 id 为 `host#port`。把 Keychain token 迁到新 id。
    private func migrateLegacyTokensIfNeeded() {
        for host in hosts {
            let legacyId = "\(host.host):\(host.port)"
            let newId = host.id
            guard legacyId != newId else { continue }

            if let token = KeychainHelper.shared.getToken(for: legacyId) {
                KeychainHelper.shared.saveToken(token, for: newId)
                KeychainHelper.shared.deleteToken(for: legacyId)
                print("🔑 迁移 Keychain token: \(legacyId) → \(newId)")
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
                print("⚠️ 保存 RemoteHost 失败: \(error)")
            }
        }
    }

    func add(_ host: RemoteHost) {
        if let idx = hosts.firstIndex(where: { $0.id == host.id }) {
            hosts[idx] = host
        } else {
            hosts.append(host)
        }
        save()
        notifyChange()
    }

    func remove(id: String) {
        hosts.removeAll { $0.id == id }
        KeychainHelper.shared.deleteToken(for: id)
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
}

