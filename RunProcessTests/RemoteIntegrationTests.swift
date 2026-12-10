//
//  RemoteIntegrationTests.swift
//  RunProcessTests
//
//  本机回环集成测试：真实启动被控端服务，走完整的配对 v2 认证、
//  加密通道、执行、取消、超时以及远程别名/工作流/历史。
//

import XCTest
import RemoteProcessProtocol
import RemoteLinkKit

#if BETA
@testable import RunProcess_Preview
#else
@testable import RunProcess
#endif

final class RemoteIntegrationTests: XCTestCase {
    
    private var host: RemoteHost!
    private var token = ""
    private var clientId = ""
    private var originalCapabilities: Set<RemoteCapability> = []
    private var aliasName = ""
    private var workflowName = ""
    private static var configuredServer = false
    
    private static var integrationEnabled: Bool {
        ProcessInfo.processInfo.environment["RUN_REMOTE_INTEGRATION_TESTS"] == "1"
    }

    override func setUp() async throws {
        // 本机回环测试会真实开监听端口；默认跳过，避免和正在运行的
        // RunProcess、CI 端口策略或上一次测试进程抢端口。
        guard Self.integrationEnabled else { return }

        if !Self.configuredServer {
            Self.configuredServer = true
            RemoteDebugLog.reset()
            RemoteServerManager.shared.stop()
            let base = Int.random(in: 56000...59999)
            RemoteServerManager.webSocketPort = UInt16(base)
            RemoteServerManager.pairingPort = UInt16(base + 1)
            try await Task.sleep(nanoseconds: 300_000_000)
        }
        
        originalCapabilities = RemoteAccessPolicyStore.shared.allowedCapabilities
        for capability in RemoteCapability.allCases {
            RemoteAccessPolicyStore.shared.setAllowed(capability, enabled: true)
        }
        
        token = PairingToken.generate(deviceName: "IntegrationTest").rawValue
        clientId = RemoteAuthV2.clientId(from: token)
        let authKey = RemoteAuthV2.authKey(from: token)
        KeychainHelper.shared.saveAuthKey(authKey, forClientId: clientId)
        
        let record = PairedClient(deviceName: "IntegrationTest", tokenHash: clientId)
        PairedClientStore.shared.add(record)
        
        host = RemoteHost(
            name: "Loopback",
            host: "127.0.0.1",
            port: Int(RemoteServerManager.webSocketPort),
            pairingPort: Int(RemoteServerManager.pairingPort),
            serverId: "integration-server"
        )
        KeychainHelper.shared.saveToken(token, for: host.storageId)
        
        RemoteServerManager.shared.start()
        try await Task.sleep(nanoseconds: 600_000_000)
    }
    
    override func tearDown() async throws {
        guard let host else { return }
        RemoteClientManager.shared.invalidate(hostId: host.id)
        await RemoteConnectionManager.shared.invalidateSession(for: host.id)
        // 服务端在同一个测试进程内只启动一次，避免反复 start/stop 的端口释放竞态。
        KeychainHelper.shared.deleteToken(for: host.storageId)
        KeychainHelper.shared.deleteAuthKey(forClientId: clientId)
        if let record = PairedClientStore.shared.verify(clientId: clientId) {
            PairedClientStore.shared.remove(id: record.id)
        }
        if !aliasName.isEmpty {
            AliasStore.shared.remove(name: aliasName)
        }
        if !workflowName.isEmpty {
            WorkflowStore.shared.remove(name: workflowName)
        }
        for capability in RemoteCapability.allCases {
            RemoteAccessPolicyStore.shared.setAllowed(
                capability,
                enabled: originalCapabilities.contains(capability))
        }
        try await Task.sleep(nanoseconds: 100_000_000)
    }
    
    func testExecuteStreamsAndReturnsOutput() async throws {
        guard Self.integrationEnabled else {
            throw XCTSkip("Set RUN_REMOTE_INTEGRATION_TESTS=1 to run the loopback remote test.")
        }
        var streamed = Data()
        let output = try await RemoteExecutor().execute(
            command: "printf 'hello'",
            on: host,
            kind: .command,
            timeout: 10,
            onOutput: { streamed.append($0) }
        )
        XCTAssertEqual(output, "hello")
        XCTAssertEqual(String(decoding: streamed, as: UTF8.self), "hello")
    }
}
