//
//  RemoteV2Tests.swift
//  RunProcessTests
//

import XCTest
import CryptoKit
import RemoteProcessProtocol
import RemoteLinkKit

#if BETA
@testable import RunProcess_Preview
#else
@testable import RunProcess
#endif

final class RemoteAuthV2Tests: XCTestCase {

    func testProofIsDeterministicAndVerifies() {
        let token = String(repeating: "a", count: 64)
        let key = RemoteAuthV2.authKey(from: token)
        let clientNonce = Data(repeating: 0x01, count: 32)
        let serverNonce = Data(repeating: 0x02, count: 32)

        let proof = RemoteAuthV2.proof(authKey: key, clientNonce: clientNonce, serverNonce: serverNonce)
        XCTAssertTrue(RemoteAuthV2.verify(
            proof: proof,
            authKey: key,
            clientNonce: clientNonce,
            serverNonce: serverNonce))
        XCTAssertFalse(RemoteAuthV2.verify(
            proof: proof,
            authKey: RemoteAuthV2.authKey(from: "other"),
            clientNonce: clientNonce,
            serverNonce: serverNonce))
    }

    func testBothSidesDeriveSameSessionKey() {
        let token = String(repeating: "b", count: 64)
        let key = RemoteAuthV2.authKey(from: token)
        let clientNonce = Data(repeating: 0x03, count: 32)
        let serverNonce = Data(repeating: 0x04, count: 32)

        XCTAssertEqual(
            RemoteAuthV2.sessionKey(authKey: key, clientNonce: clientNonce, serverNonce: serverNonce),
            RemoteAuthV2.sessionKey(authKey: key, clientNonce: clientNonce, serverNonce: serverNonce))
    }

    func testClientIdIsStableAndNotTheToken() {
        let token = String(repeating: "c", count: 64)
        let id = RemoteAuthV2.clientId(from: token)
        XCTAssertEqual(id, RemoteAuthV2.clientId(from: token))
        XCTAssertNotEqual(id, token)
        XCTAssertEqual(id.count, 64)
    }
}

final class RemotePairingEncryptionTests: XCTestCase {

    func testTokenRoundTripsEncrypted() throws {
        let code = "123456"
        let serverId = "server-1"
        let nonce = Data(repeating: 0x05, count: 32)
        let pairKey = PairingHandshake.derivePairKey(code: code, serverId: serverId, nonce: nonce)
        let token = String(repeating: "d", count: 64)

        let wrapped = try RemotePairingEncryptedResponse.wrap(
            token: token,
            deviceId: serverId,
            pairKey: pairKey,
            nonce: nonce)
        XCTAssertFalse(wrapped.ciphertext.contains(token))

        let payload = try wrapped.unwrap(pairKey: pairKey, nonce: nonce)
        XCTAssertEqual(payload.token, token)
        XCTAssertEqual(payload.deviceId, serverId)
    }

    func testWrongCodeCannotUnwrap() throws {
        let nonce = Data(repeating: 0x06, count: 32)
        let rightKey = PairingHandshake.derivePairKey(code: "123456", serverId: "s", nonce: nonce)
        let wrongKey = PairingHandshake.derivePairKey(code: "654321", serverId: "s", nonce: nonce)
        let wrapped = try RemotePairingEncryptedResponse.wrap(
            token: "secret",
            deviceId: "s",
            pairKey: rightKey,
            nonce: nonce)
        XCTAssertThrowsError(try wrapped.unwrap(pairKey: wrongKey, nonce: nonce))
    }
}

final class RemoteCommandComposerTests: XCTestCase {

    func testRootCommandEncodesOriginalCommandSafely() {
        let command = "echo \"hello\" && rm -rf '/tmp/a b'"
        let wrapped = RemoteCommandComposer.rootCommand(command)
        let encoded = Data(command.utf8).base64EncodedString()

        XCTAssertTrue(wrapped.contains(encoded))
        XCTAssertTrue(wrapped.contains("with administrator privileges"))
        XCTAssertTrue(wrapped.contains("/bin/zsh -l -s"))
        XCTAssertFalse(wrapped.contains("rm -rf"))
    }

    func testRootPayloadRoundTrips() {
        let command = "echo \"hello\" && rm -rf '/tmp/a b'"
        let wrapped = RemoteCommandComposer.rootCommand(command)
        XCTAssertEqual(RemoteCommandComposer.rootPayload(in: wrapped), command)
    }

    func testRootPayloadRejectsUnwrappedCommand() {
        XCTAssertNil(RemoteCommandComposer.rootPayload(in: "sudo rm -rf /"))
        XCTAssertNil(RemoteCommandComposer.rootPayload(in: "osascript -e 'do shell script \"rm -rf /\"'"))
    }
}

final class RemotePayloadCompatibilityTests: XCTestCase {

    func testLegacyHostJSONDecodesWithDefaults() throws {
        let json = #"{"name":"Mac","host":"192.168.1.10","port":52731}"#
        let host = try JSONDecoder().decode(RemoteHost.self, from: Data(json.utf8))
        XCTAssertEqual(host.pairingPort, 52732)
        XCTAssertNil(host.serverId)
        XCTAssertEqual(host.storageId, host.id)
    }

    func testHostStorageIdUsesServerId() throws {
        let host = RemoteHost(name: "Mac", host: "192.168.1.10", serverId: "server-1")
        XCTAssertEqual(host.storageId, "server-1")
        XCTAssertEqual(host.id, "192.168.1.10#52731")
    }

    func testExtendedPayloadRoundTrip() throws {
        let payload = RemoteExecPayload(
            id: "1",
            cmd: "deploy production",
            kind: RemoteExecPayload.Kind.command.rawValue,
            timeout: 600,
            validationCommand: "deploy production",
            action: "run",
            name: "deploy",
            value: "production",
            query: "git",
            limit: 20,
            resolve: true)
        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(RemoteExecPayload.self, from: data)
        XCTAssertEqual(decoded.validationCommand, "deploy production")
        XCTAssertEqual(decoded.name, "deploy")
        XCTAssertEqual(decoded.query, "git")
        XCTAssertEqual(decoded.limit, 20)
        XCTAssertTrue(decoded.shouldResolve)
    }
}
