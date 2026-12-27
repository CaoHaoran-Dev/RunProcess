//
//  RemoteHostsPane.swift
//  RunProcess
//
//  Created by Haoran on 2026/11/7.
//


import SwiftUI
import RemoteLinkKit
import RemoteProcessProtocol
internal import AppKit

/// 远程设置里的二级页面，使用系统设置风格的导航推入。
enum SettingsSubpage: Hashable {
    case permissions
    case blockedWords
    case audit
    case themePalette

    var title: String {
        switch self {
        case .permissions:
            return NSLocalizedString("settings.remote.capability.header", comment: "")
        case .blockedWords:
            return NSLocalizedString("settings.remote.blocked.header", comment: "")
        case .audit:
            return NSLocalizedString("settings.remote.audit.header", comment: "")
        case .themePalette:
            return NSLocalizedString("theme.ansi.palette.title", comment: "")
        }
    }
}

struct RemoteHostsPane: View {
    @State private var editingHost: RemoteHost? = nil
    @State private var hostStatus: [String: String] = [:]
    @State private var testingHosts: Set<String> = []
    @State private var timeoutMinutes: Int = max(1, Int(AppSettings.remoteCommandTimeout / 60))
    @State private var hostMaxTimeoutMinutes: Int = max(1, Int(AppSettings.remoteMaxCommandTimeout / 60))

    @State private var remoteHosts: [RemoteHost] = RemoteHostStore.shared.hosts
    @State private var pairedClients: [PairedClient] = PairedClientStore.shared.clients

    @State private var isPresentingAdd = false
    @State private var allowControl = AppSettings.allowRemoteControl

    @State private var showingPairingAlert = false
    @State private var currentPairingCode = ""

    var body: some View {
        mainPage
    }

    // MARK: - 主页

    private var mainPage: some View {
        Group {
            Section {
                Toggle(NSLocalizedString("settings.remote.allowControl", comment: ""), isOn: $allowControl)
                    .font(.system(size: 13))
                    .onChange(of: allowControl) {
                        AppSettings.allowRemoteControl = $0
                    }

                Text(NSLocalizedString("settings.remote.allowControl.hint", comment: ""))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)

                // 打开远程控制后，对端不会自动刷新连接，需要重连或新开窗口。
                Text(NSLocalizedString("settings.remote.allowControl.reconnect", comment: ""))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                // 默认不放行任何能力：开启远程控制后如果一项都没勾，
                // 必须在界面上说清楚，否则远程命令会全部被拒。
                // 远程控制关着的时候不提这件事，避免制造无谓的警告。
                if allowControl, RemoteAccessPolicyStore.shared.allowedCapabilities.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                            .font(.system(size: 11))
                        Text(NSLocalizedString("settings.remote.capability.none", comment: ""))
                            .font(.system(size: 11))
                            .foregroundColor(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } header: {
                Label(NSLocalizedString("settings.remote.hostMode", comment: ""), systemImage: "macmini")
            }

            Section {
                Picker(NSLocalizedString("settings.remote.timeout", comment: ""), selection: $timeoutMinutes) {
                    ForEach([1, 5, 10, 30, 60], id: \.self) { minutes in
                        Text(String(format: NSLocalizedString("settings.remote.timeout.minutes", comment: ""), minutes))
                            .tag(minutes)
                    }
                }
                .font(.system(size: 13))
                .onChange(of: timeoutMinutes) {
                    AppSettings.remoteCommandTimeout = TimeInterval(max(1, $0) * 60)
                }
                Text(NSLocalizedString("settings.remote.timeout.hint", comment: ""))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            } header: {
                Label(NSLocalizedString("settings.remote.execution", comment: ""), systemImage: "timer")
            }

            Section {
                LabeledContent(NSLocalizedString("settings.remote.env.shell", comment: "")) {
                    Text(AppSettings.resolvedShellPath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                LabeledContent(NSLocalizedString("settings.remote.env.cwd", comment: "")) {
                    Text((AppSettings.resolvedWorkingDirectory as NSString).abbreviatingWithTildeInPath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                LabeledContent(NSLocalizedString("settings.remote.env.path", comment: "")) {
                    Text(AppSettings.customPathEnabled && AppSettings.isZshShell
                         ? NSLocalizedString("settings.remote.env.path.enabled", comment: "")
                         : NSLocalizedString("settings.remote.env.path.disabled", comment: ""))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                LabeledContent(NSLocalizedString("settings.remote.env.pty", comment: "")) {
                    Text(AppSettings.ptyEnabled
                         ? NSLocalizedString("settings.remote.env.path.enabled", comment: "")
                         : NSLocalizedString("settings.remote.env.path.disabled", comment: ""))
                        .font(.system(size: 11))
                        .foregroundColor(AppSettings.ptyEnabled ? .green : .secondary)
                }
                Picker(NSLocalizedString("settings.remote.maxTimeout", comment: ""),
                       selection: $hostMaxTimeoutMinutes) {
                    ForEach([5, 10, 30, 60, 120], id: \.self) { minutes in
                        Text(String(format: NSLocalizedString("settings.remote.timeout.minutes", comment: ""), minutes))
                            .tag(minutes)
                    }
                }
                .font(.system(size: 13))
                .onChange(of: hostMaxTimeoutMinutes) {
                    AppSettings.remoteMaxCommandTimeout = TimeInterval(max(1, $0) * 60)
                }
                Text(NSLocalizedString("settings.remote.env.hint", comment: ""))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Label(NSLocalizedString("settings.remote.env.header", comment: ""), systemImage: "gearshape.2")
            }

            if allowControl {
                Section {
                    if pairedClients.isEmpty {
                        Text(NSLocalizedString("settings.remote.noClients", comment: ""))
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(pairedClients) { client in
                            HStack(spacing: 10) {
                                Image(systemName: "laptopcomputer")
                                    .foregroundColor(.blue)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(client.deviceName)
                                        .font(.system(size: 13, weight: .medium))
                                    Text(clientDetail(client))
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Button {
                                    RemoteServerManager.shared.disconnectClient(clientId: client.clientId)
                                } label: {
                                    Text(NSLocalizedString("settings.remote.disconnect", comment: ""))
                                }
                                .buttonStyle(.borderless)
                                Button {
                                    PairedClientStore.shared.remove(id: client.id)
                                    reload()
                                } label: {
                                    Text(NSLocalizedString("button.remove", comment: ""))
                                        .foregroundColor(.red)
                                }
                                .buttonStyle(.borderless)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    Label(NSLocalizedString("settings.remote.clients", comment: ""), systemImage: "person.2")
                }

                Section {
                    SettingsNavigationRow(value: SettingsSubpage.permissions) {
                        HStack(spacing: 10) {
                            Image(systemName: "lock.shield")
                                .foregroundColor(.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(NSLocalizedString("settings.remote.capability.header", comment: ""))
                                    .font(.system(size: 13, weight: .medium))
                                Text(NSLocalizedString("settings.remote.capability.subtitle", comment: ""))
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }

                    SettingsNavigationRow(value: SettingsSubpage.blockedWords) {
                        HStack(spacing: 10) {
                            Image(systemName: "nosign")
                                .foregroundColor(.red)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(NSLocalizedString("settings.remote.blocked.header", comment: ""))
                                    .font(.system(size: 13, weight: .medium))
                                Text(blockedWordsSummary)
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }

                    SettingsNavigationRow(value: SettingsSubpage.audit) {
                        HStack(spacing: 10) {
                            Image(systemName: "list.bullet.rectangle")
                                .foregroundColor(.purple)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(NSLocalizedString("settings.remote.audit.header", comment: ""))
                                    .font(.system(size: 13, weight: .medium))
                                Text(NSLocalizedString("settings.remote.audit.subtitle", comment: ""))
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }

            Section {
                if remoteHosts.isEmpty {
                    Text(NSLocalizedString("settings.remote.empty", comment: ""))
                        .foregroundColor(.secondary)
                } else {
                    ForEach(remoteHosts) { host in
                        HStack(spacing: 10) {
                            Image(systemName: "server.rack")
                                .foregroundColor(.green)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(host.name)
                                    .font(.system(size: 13, weight: .medium))
                                Text(displayAddress(for: host))
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(.secondary)
                                if let status = hostStatus[host.id] {
                                    Text(status)
                                        .font(.system(size: 10))
                                        .foregroundColor(.secondary)
                                }
                            }
                            Spacer()
                            Button {
                                testHost(host)
                            } label: {
                                if testingHosts.contains(host.id) {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "bolt.horizontal.circle")
                                }
                            }
                            .buttonStyle(.borderless)
                            .help(NSLocalizedString("settings.remote.test", comment: ""))

                            Button {
                                editingHost = host
                            } label: {
                                Image(systemName: "key")
                                    .foregroundColor(.orange)
                            }
                            .buttonStyle(.borderless)
                            .help(NSLocalizedString("settings.remote.repair", comment: ""))

                            Button {
                                RemoteHostStore.shared.remove(id: host.id)
                                reload()
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundColor(.red)
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Button(NSLocalizedString("settings.remote.add", comment: "")) {
                    isPresentingAdd = true
                }
            } header: {
                Label(NSLocalizedString("settings.remote.devices", comment: ""), systemImage: "desktopcomputer")
            }
        }
        .sheet(isPresented: $isPresentingAdd) {
            AddRemoteHostSheet(
                onSuccess: {
                    reload()
                    isPresentingAdd = false
                },
                onCancel: { isPresentingAdd = false }
            )
        }
        .sheet(item: $editingHost) { host in
            AddRemoteHostSheet(
                initialHost: host,
                onSuccess: {
                    reload()
                    editingHost = nil
                },
                onCancel: { editingHost = nil }
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ShowRemotePairingCode"))) { notif in
            if let code = notif.object as? String {
                self.currentPairingCode = code
                self.showingPairingAlert = true
            }
        }
        .alert(isPresented: $showingPairingAlert) {
            Alert(
                title: Text(NSLocalizedString("settings.remote.pairingRequest", comment: "")),
                message: Text("\(NSLocalizedString("settings.remote.pairingCodeIs", comment: "")) \(currentPairingCode)"),
                dismissButton: .default(Text(NSLocalizedString("button.ok", comment: "")))
            )
        }
    }

    private func displayAddress(for host: RemoteHost) -> String {
        if HostAddress.isIPv6(host.host) {
            return "[\(host.host)]:\(host.port)"
        }
        return "\(host.host):\(host.port)"
    }

    private var blockedWordsSummary: String {
        let count = RemoteAccessPolicyStore.shared.blockedWords.count
        if count == 0 {
            return NSLocalizedString("settings.remote.blocked.empty", comment: "")
        }
        return String(format: NSLocalizedString("settings.remote.blocked.summary", comment: ""), count)
    }

    private func clientDetail(_ client: PairedClient) -> String {
        var parts: [String] = []
        if let lastSeen = client.lastSeenAt {
            parts.append(NSLocalizedString("settings.remote.lastSeen", comment: "") + " " +
                         lastSeen.formatted(date: .abbreviated, time: .shortened))
        } else {
            parts.append(NSLocalizedString("settings.remote.paired", comment: ""))
        }
        if let ip = client.lastIP { parts.append(ip) }
        return parts.joined(separator: " · ")
    }

    private func testHost(_ host: RemoteHost) {
        guard !testingHosts.contains(host.id) else { return }
        testingHosts.insert(host.id)
        hostStatus[host.id] = NSLocalizedString("settings.remote.testing", comment: "")
        Task {
            do {
                let latency = try await RemoteClientManager.shared.client(for: host).ping()
                hostStatus[host.id] = String(
                    format: NSLocalizedString("settings.remote.latency", comment: ""),
                    Int(latency * 1000)
                )
                RemoteHostStore.shared.touch(id: host.id)
            } catch {
                hostStatus[host.id] = error.localizedDescription
            }
            testingHosts.remove(host.id)
        }
    }

    private func reload() {
        remoteHosts = RemoteHostStore.shared.hosts
        pairedClients = PairedClientStore.shared.clients
    }
}

/// 远程设置二级页面，使用原生 NavigationStack 推入，
/// 返回按钮由系统设置风格工具栏提供。
struct RemoteSubpageView: View {
    let subpage: SettingsSubpage

    var body: some View {
        Form {
            switch subpage {
            case .permissions:
                RemotePermissionsDetail()
            case .blockedWords:
                RemoteBlockedWordsDetail()
            case .audit:
                RemoteAuditDetail()
            case .themePalette:
                EmptyView()
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
        .navigationTitle(subpage.title)
    }
}

// MARK: - 权限详情页

private struct RemotePermissionsDetail: View {
    @State private var allowed: Set<RemoteCapability> = RemoteAccessPolicyStore.shared.allowedCapabilities

    var body: some View {
        Section {
            ForEach(RemoteCapability.allCases) { capability in
                Toggle(NSLocalizedString(capability.displayNameKey, comment: ""), isOn: binding(for: capability))
                    .font(.system(size: 13))
            }
            Text(NSLocalizedString("settings.remote.capability.hint", comment: ""))
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            if allowed.isEmpty {
                Text(NSLocalizedString("settings.remote.capability.none", comment: ""))
                    .font(.system(size: 11))
                    .foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func binding(for capability: RemoteCapability) -> Binding<Bool> {
        Binding(
            get: { allowed.contains(capability) },
            set: { newValue in
                RemoteAccessPolicyStore.shared.setAllowed(capability, enabled: newValue)
                allowed = RemoteAccessPolicyStore.shared.allowedCapabilities
            }
        )
    }
}

// MARK: - 违禁词详情页

private struct RemoteBlockedWordsDetail: View {
    @State private var words: [String] = RemoteAccessPolicyStore.shared.blockedWords
    @State private var newWord: String = ""

    var body: some View {
        Section {
            if words.isEmpty {
                Text(NSLocalizedString("settings.remote.blocked.empty", comment: ""))
                    .foregroundColor(.secondary)
            } else {
                ForEach(words, id: \.self) { word in
                    HStack {
                        Text(word)
                            .font(.system(size: 12, design: .monospaced))
                        Spacer()
                        Button {
                            RemoteAccessPolicyStore.shared.removeBlockedWord(word)
                            reload()
                        } label: {
                            Image(systemName: "trash").foregroundColor(.red)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }

            HStack(spacing: 8) {
                TextField(NSLocalizedString("settings.remote.blocked.placeholder", comment: ""), text: $newWord)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .onSubmit { addWord() }
                Button(NSLocalizedString("settings.remote.blocked.add", comment: "")) { addWord() }
                    .disabled(newWord.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Text(NSLocalizedString("settings.remote.blocked.hint", comment: ""))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    private func addWord() {
        RemoteAccessPolicyStore.shared.addBlockedWord(newWord)
        newWord = ""
        reload()
    }

    private func reload() {
        words = RemoteAccessPolicyStore.shared.blockedWords
    }
}

// MARK: - 配对 Sheet

struct AddRemoteHostSheet: View {
    let initialHost: RemoteHost?
    let onSuccess: () -> Void
    let onCancel: () -> Void

    @State private var name: String
    @State private var host: String
    @State private var portText: String
    @State private var pairingPortText: String

    @State private var step: Step = .inputHost
    @State private var pairingCode = ""
    @State private var challengeInfo: RemotePairingHello?
    @State private var errorMessage: String?
    @State private var isProcessing = false

    init(initialHost: RemoteHost? = nil,
         onSuccess: @escaping () -> Void,
         onCancel: @escaping () -> Void) {
        self.initialHost = initialHost
        self.onSuccess = onSuccess
        self.onCancel = onCancel
        _name = State(initialValue: initialHost?.name ?? "")
        _host = State(initialValue: initialHost?.host ?? "")
        _portText = State(initialValue: String(initialHost?.port ?? 52731))
        _pairingPortText = State(initialValue: String(initialHost?.pairingPort ?? 52732))
    }

    enum Step {
        case inputHost
        case inputCode
    }

    var body: some View {
        VStack(spacing: 16) {
            Text(step == .inputHost
                 ? NSLocalizedString("settings.remote.add.title", comment: "")
                 : NSLocalizedString("settings.remote.pairingRequest", comment: ""))
                .font(.headline)

            if step == .inputHost {
                inputHostView
            } else {
                inputCodeView
            }

            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .foregroundColor(.red)
                    .font(.system(size: 11))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Button(NSLocalizedString("button.cancel", comment: "")) {
                    onCancel()
                }
                Spacer()
                if step == .inputHost {
                    Button(NSLocalizedString("settings.remote.requestPairing", comment: "")) {
                        requestPairing()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isProcessing || host.isEmpty)
                } else {
                    Button(NSLocalizedString("settings.remote.pair", comment: "")) {
                        verifyPairing()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isProcessing || pairingCode.isEmpty)
                }
            }
        }
        .padding(20)
        .frame(width: 340)
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("PreFillRemoteHost"))) { notif in
            if let ip = notif.object as? String {
                self.host = HostAddress.stripPort(ip)
            }
        }
    }

    private var inputHostView: some View {
        VStack(spacing: 8) {
            TextField(NSLocalizedString("settings.remote.field.name", comment: ""), text: $name)
                .textFieldStyle(.roundedBorder)

            TextField(NSLocalizedString("settings.remote.field.host", comment: ""), text: $host)
                .textFieldStyle(.roundedBorder)

            HStack(spacing: 8) {
                Text(NSLocalizedString("settings.remote.field.port", comment: ""))
                    .font(.system(size: 12))
                TextField("52731", text: $portText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(width: 90)
                Text(NSLocalizedString("settings.remote.field.pairingPort", comment: ""))
                    .font(.system(size: 12))
                TextField("52732", text: $pairingPortText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(width: 90)
                Spacer()
            }

            Text(NSLocalizedString("settings.remote.portNote", comment: ""))
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var inputCodeView: some View {
        VStack(spacing: 12) {
            Text(NSLocalizedString("settings.remote.codeHint", comment: ""))
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            TextField(NSLocalizedString("settings.remote.field.code", comment: ""), text: $pairingCode)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 16, design: .monospaced))
                .multilineTextAlignment(.center)
        }
    }

    private func requestPairing() {
        let normalizedHost = HostAddress.stripPort(host)
        guard HostAddress.isValid(normalizedHost) else {
            errorMessage = NSLocalizedString("settings.remote.error.host.invalid", comment: "")
            return
        }
        guard let execPort = Int(portText), (1...65535).contains(execPort) else {
            errorMessage = NSLocalizedString("settings.remote.error.port", comment: "")
            return
        }
        guard let pairingPort = Int(pairingPortText), (1...65535).contains(pairingPort) else {
            errorMessage = NSLocalizedString("settings.remote.error.port", comment: "")
            return
        }

        host = normalizedHost
        isProcessing = true
        errorMessage = nil

        Task {
            do {
                let endpointHost = HostAddress.formattedForURL(normalizedHost)
                let config = ConnectionConfig(
                    host: endpointHost,
                    port: pairingPort,
                    pairingPort: pairingPort,
                    scheme: .ws,
                    connectTimeout: 10
                )
                print("🔌 [Pair] hello to ws://\(endpointHost):\(pairingPort)")
                let client = HTTPPairingClient(config: config)
                let helloData = try await client.hello()
                let hello = try JSONDecoder().decode(RemotePairingHello.self, from: helloData)
                print("✅ [Pair] hello received (v\(hello.authVersion))")

                DispatchQueue.main.async {
                    self.challengeInfo = hello
                    self.step = .inputCode
                    self.isProcessing = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "\(normalizedHost):\(pairingPort) - \(error.localizedDescription)"
                    self.isProcessing = false
                }
            }
        }
    }

    private func verifyPairing() {
        guard let hello = challengeInfo else { return }

        let normalizedHost = HostAddress.stripPort(host)
        guard HostAddress.isValid(normalizedHost) else {
            errorMessage = NSLocalizedString("settings.remote.error.host.invalid", comment: "")
            return
        }
        guard let execPort = Int(portText), (1...65535).contains(execPort) else {
            errorMessage = NSLocalizedString("settings.remote.error.port", comment: "")
            return
        }

        guard let pairingPort = Int(pairingPortText), (1...65535).contains(pairingPort) else {
            errorMessage = NSLocalizedString("settings.remote.error.port", comment: "")
            return
        }

        isProcessing = true
        errorMessage = nil

        Task {
            do {
                let nonce = Data(hexString: hello.nonce)
                let pairKey = PairingHandshake.derivePairKey(
                    code: pairingCode,
                    serverId: hello.serverId,
                    nonce: nonce
                )
                let proof = PairingHandshake.computeProof(pairKey: pairKey, nonce: nonce)

                let req = RemotePairingVerifyRequest(
                    proof: proof.map { String(format: "%02x", $0) }.joined(),
                    cipherId: AESGCMCipher.cipherId,
                    deviceName: Host.current().localizedName ?? "Mac",
                    sessionId: hello.sessionId
                )

                let endpointHost = HostAddress.formattedForURL(normalizedHost)
                let config = ConnectionConfig(
                    host: endpointHost,
                    port: pairingPort,
                    pairingPort: pairingPort,
                    scheme: .ws,
                    connectTimeout: 10
                )
                print("🔌 [Pair] verify to ws://\(endpointHost):\(pairingPort)")
                let client = HTTPPairingClient(config: config)
                let verifyData = try await client.verify(body: JSONEncoder().encode(req))
                let encrypted = try JSONDecoder().decode(RemotePairingEncryptedResponse.self, from: verifyData)
                let payload = try encrypted.unwrap(pairKey: pairKey, nonce: nonce)
                print("✅ [Pair] verify ok (encrypted token)")

                DispatchQueue.main.async {
                    let finalName = name.trimmingCharacters(in: .whitespaces).isEmpty ? normalizedHost : name
                    let remoteHost = RemoteHost(
                        name: finalName,
                        host: normalizedHost,
                        port: execPort,
                        pairingPort: pairingPort,
                        serverId: payload.deviceId
                    )
                    KeychainHelper.shared.saveToken(payload.token, for: remoteHost.storageId)
                    KeychainHelper.shared.deleteToken(for: remoteHost.id)
                    RemoteHostStore.shared.add(remoteHost)
                    onSuccess()
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = error.localizedDescription
                    self.isProcessing = false
                }
            }
        }
    }
}



// MARK: - 远程审计详情页

private struct RemoteAuditDetail: View {
    @State private var entries: [RemoteAuditEntry] = RemoteAuditLog.shared.entries()

    var body: some View {
        Section {
            if entries.isEmpty {
                Text(NSLocalizedString("settings.remote.audit.empty", comment: ""))
                    .foregroundColor(.secondary)
            } else {
                ForEach(entries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(entry.deviceName)
                                .font(.system(size: 12, weight: .medium))
                            Text(entry.ip)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.secondary)
                            Spacer()
                            if entry.cancelled {
                                Text(NSLocalizedString("settings.remote.audit.cancelled", comment: ""))
                                    .font(.system(size: 10))
                                    .foregroundColor(.orange)
                            } else if let exit = entry.exitCode, exit != 0 {
                                Text("exit \(exit)")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(.red)
                            } else {
                                Image(systemName: "checkmark.circle")
                                    .font(.system(size: 10))
                                    .foregroundColor(.green)
                            }
                        }
                        Text(entry.command)
                            .font(.system(size: 11, design: .monospaced))
                            .lineLimit(2)
                        HStack(spacing: 8) {
                            Text(entry.kind)
                            Text(entry.date.formatted(date: .abbreviated, time: .standard))
                            if let duration = entry.duration {
                                Text(String(format: "%.1fs", duration))
                            }
                            if entry.truncated {
                                Text(NSLocalizedString("settings.remote.audit.truncated", comment: ""))
                            }
                        }
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }

            Button(NSLocalizedString("settings.remote.audit.clear", comment: "")) {
                RemoteAuditLog.shared.clear()
                entries = []
            }
            .disabled(entries.isEmpty)
        }
        .onAppear { entries = RemoteAuditLog.shared.entries() }
    }
}
