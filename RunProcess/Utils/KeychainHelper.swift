//
//  KeychainHelper.swift
//  RunProcess
//
//  Created by Haoran on 2026/11/7.
//

import Foundation
import Security

/// Keychain 的读写都要能从网络回调线程访问，因此显式标成 nonisolated。
/// Security API 本身是线程安全的。
nonisolated final class KeychainHelper: @unchecked Sendable {
    static let shared = KeychainHelper()
    #if DEBUG
    private let service = "com.runprocess.remote.debug"
    #else
    private let service = "com.runprocess.remote"
    #endif

    /// 调试页展示当前使用的 Keychain service（不包含任何密钥内容）。
    var serviceName: String { service }

    private init() {}

    // MARK: - 客户端 token（被控端地址侧）

    /// 保存远程主机的 Token
    func saveToken(_ token: String, for hostId: String) {
        guard let data = token.data(using: .utf8) else { return }
        save(data, for: hostId)
    }

    /// 读取 Token
    func getToken(for hostId: String) -> String? {
        guard let data = data(for: hostId) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// 删除 Token
    func deleteToken(for hostId: String) {
        delete(for: hostId)
    }

    // MARK: - 被控端 authKey（按 clientId 索引）

    func saveAuthKey(_ key: Data, forClientId clientId: String) {
        save(key, for: Self.clientAccount(clientId))
    }

    func getAuthKey(forClientId clientId: String) -> Data? {
        data(for: Self.clientAccount(clientId))
    }

    func deleteAuthKey(forClientId clientId: String) {
        delete(for: Self.clientAccount(clientId))
    }

    private static func clientAccount(_ clientId: String) -> String {
        "client-auth-\(clientId)"
    }

    // MARK: - 通用

    private func save(_ data: Data, for account: String) {
        delete(for: account)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        SecItemAdd(query as CFDictionary, nil)
    }

    private func data(for account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var dataTypeRef: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &dataTypeRef)

        if status == errSecSuccess, let data = dataTypeRef as? Data {
            return data
        }
        return nil
    }

    private func delete(for account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
