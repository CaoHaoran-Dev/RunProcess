//
//  RemotePairingV2.swift
//  RunProcess
//
//  App 层配对/认证 v2。
//
//  v1 的问题：长期 token 通过明文 HTTP 返回，client-auth 又把 tokenHash
//  直接当会话密钥的 sharedSecret 明文送到对端。任何能抓包的人都能解密
//  会话或冒充客户端。v2 做三件事：
//    1. 配对响应里的 token 用配对码派生的密钥加密；
//    2. 会话认证改成 HMAC 挑战响应，secret 不再过网；
//    3. 服务端保存 authKey（Keychain），客户端保存 token（Keychain）。
//

import Foundation
import CryptoKit
import RemoteProcessProtocol

/// 协议版本。两端不一致时直接拒绝，避免半旧半新的连接出现奇怪行为。
nonisolated enum RemoteProtocolV2 {
    static let version = 2
    static let authKeyInfo = Data("RunProcess-AuthKey-v2".utf8)
    static let sessionInfo = Data("RunProcess-Session-v2".utf8)
    static let proofPrefix = Data("RunProcess-Auth-v2".utf8)
    static let pairWrapInfo = Data("RunProcess-PairWrap-v2".utf8)
    static let pairWrapAAD = Data("RunProcess-PairWrap-v2".utf8)
    static let customAuthType = "client-auth-v2"
    static let execType = "exec-v2"
}

// MARK: - 配对消息（App 自定义，替代 PairingHandshake 的明文响应）

nonisolated struct RemotePairingHello: Codable, Sendable {
    let serverId: String
    let nonce: String                 // hex
    let supportedCiphers: [UInt16]
    let serverName: String?
    let authVersion: Int
    let sessionId: String
}

nonisolated struct RemotePairingVerifyRequest: Codable, Sendable {
    let proof: String                 // hex HMAC
    let cipherId: UInt16
    let deviceName: String?
    let sessionId: String?
}

nonisolated struct RemotePairingEncryptedResponse: Codable, Sendable {
    let authVersion: Int
    let serverId: String
    let ciphertext: String            // base64(AES-GCM combined)

    static func wrap(token: String,
                     deviceId: String,
                     pairKey: Data,
                     nonce: Data) throws -> RemotePairingEncryptedResponse {
        let payload = try JSONEncoder().encode(TokenPayload(token: token, deviceId: deviceId))
        let key = KeyDerivation.deriveKey(
            sharedSecret: pairKey,
            salt: nonce,
            info: RemoteProtocolV2.pairWrapInfo
        )
        let cipher = try AESGCMCipher(key: key)
        let boxNonce = KeyDerivation.randomBytes(12)
        let sealed = try cipher.seal(payload, nonce: boxNonce, aad: RemoteProtocolV2.pairWrapAAD)
        return RemotePairingEncryptedResponse(
            authVersion: RemoteProtocolV2.version,
            serverId: deviceId,
            ciphertext: sealed.base64EncodedString()
        )
    }

    func unwrap(pairKey: Data, nonce: Data) throws -> TokenPayload {
        guard authVersion == RemoteProtocolV2.version else {
            throw RemoteProtocolError.versionMismatch
        }
        guard let sealed = Data(base64Encoded: ciphertext) else {
            throw RemoteProtocolError.invalidPayload
        }
        let key = KeyDerivation.deriveKey(
            sharedSecret: pairKey,
            salt: nonce,
            info: RemoteProtocolV2.pairWrapInfo
        )
        let cipher = try AESGCMCipher(key: key)
        let plain = try cipher.open(
            sealed,
            nonce: Data(sealed.prefix(12)),
            aad: RemoteProtocolV2.pairWrapAAD
        )
        return try JSONDecoder().decode(TokenPayload.self, from: plain)
    }

    struct TokenPayload: Codable, Sendable {
        let token: String
        let deviceId: String
    }
}

nonisolated enum RemoteProtocolError: Error, LocalizedError {
    case versionMismatch
    case invalidPayload
    case authenticationFailed

    var errorDescription: String? {
        switch self {
        case .versionMismatch:
            return NSLocalizedString("error.remote.version.mismatch", comment: "")
        case .invalidPayload:
            return NSLocalizedString("error.remote.invalid.payload", comment: "")
        case .authenticationFailed:
            return NSLocalizedString("error.remote.auth.failed", comment: "")
        }
    }
}

// MARK: - 认证 v2

nonisolated enum RemoteAuthV2 {

    /// 从长期 token 派生认证密钥。token 本身（以及它的 hash）都不再上线路。
    static func authKey(from token: String) -> Data {
        KeyDerivation.deriveKey(
            sharedSecret: Data(token.utf8),
            salt: RemoteProtocolV2.authKeyInfo,
            info: RemoteProtocolV2.authKeyInfo
        )
    }

    /// 客户端标识：SHA256(token) hex。它只是索引，不是凭据。
    static func clientId(from token: String) -> String {
        let digest = SHA256.hash(data: Data(token.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func proof(authKey: Data, clientNonce: Data, serverNonce: Data) -> Data {
        var message = RemoteProtocolV2.proofPrefix
        message.append(clientNonce)
        message.append(serverNonce)
        let mac = HMAC<SHA256>.authenticationCode(
            for: message,
            using: SymmetricKey(data: authKey)
        )
        return Data(mac)
    }

    static func verify(proof: Data, authKey: Data, clientNonce: Data, serverNonce: Data) -> Bool {
        constantTimeEqual(
            proof,
            self.proof(authKey: authKey, clientNonce: clientNonce, serverNonce: serverNonce)
        )
    }

    static func sessionKey(authKey: Data, clientNonce: Data, serverNonce: Data) -> Data {
        KeyDerivation.deriveKey(
            sharedSecret: authKey,
            salt: clientNonce + serverNonce,
            info: RemoteProtocolV2.sessionInfo
        )
    }

    static func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<a.count { diff |= a[i] ^ b[i] }
        return diff == 0
    }
}

// MARK: - 稳定的服务端身份

nonisolated enum RemoteServerIdentity {
    private static let key = "remote.serverId"

    static var serverId: String {
        if let value = UserDefaults.standard.string(forKey: key), !value.isEmpty {
            return value
        }
        let value = "runprocess-\(UUID().uuidString)"
        UserDefaults.standard.set(value, forKey: key)
        return value
    }
}
