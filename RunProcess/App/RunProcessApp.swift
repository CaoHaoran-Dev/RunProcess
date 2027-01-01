//
//  RunProcessApp.swift
//  RunProcess
//
//  Created by Haoran on 2026/8/19.
//

import SwiftUI
import KeyboardShortcuts
import Sparkle
import Network
import RemoteLinkKit
import UserNotifications

@main
struct RunProcessApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra {
            StatusMenuView(model: appDelegate.statusMenuModel, app: appDelegate)
        } label: {
            MenuBarExtraLabel()
        }
        .menuBarExtraStyle(.menu)

        Window(NSLocalizedString("window.settings.title", comment: ""), id: WindowID.settings) {
            SettingsView()
        }
        .defaultSize(width: 760, height: 520)

        Window(NSLocalizedString("window.developer.title", comment: ""), id: WindowID.developer) {
            DeveloperSettingsView()
        }
        .defaultSize(width: 760, height: 520)

        Window(NSLocalizedString("window.help.title", comment: ""), id: WindowID.help) {
            HelpView()
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 720, height: 480)
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {

    private let sessionManager = SessionManager()

    private var aboutWindow: NSWindow?

    /// MenuBarExtra 菜单里会变的 Bonjour 发现结果。
    let statusMenuModel = StatusMenuModel()
    private var keyMonitor: Any?
    private var menuModifierObserver: MenuModifierObserver?

    private var updaterController: SPUStandardUpdaterController?

    var updaterControllerForSettings: SPUStandardUpdaterController? {
        updaterController
    }

    private var hasBeenActive = false
    /// 启动后短暂忽略失焦隐藏，避免从 Xcode / 后台启动时窗口还没被看到就被收起。
    private var launchHideGraceDeadline: Date?
    private var windowObservers: [NSObjectProtocol] = []

    // MARK: - Bonjour Discovery
    private var bonjourBrowser: BonjourBrowser?
    private var discoveredHosts: [String: NWEndpoint] = [:]

    /// 是否已超时（10 秒内未发现任何设备）
    private var discoveryTimedOut = false
    /// 超时计时器
    private var discoveryTimeoutWork: DispatchWorkItem?
    private static let discoveryTimeout: TimeInterval = 10

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 图标资源变化后刷新系统通知图标缓存（后台执行，不阻塞启动）。
        AppIconCacheRefresher.refreshIfNeeded()

        // 旧版本把更新源写进了 Sparkle 的 SUFeedURL defaults。先移除再创建
        // updater，否则 Sparkle 启动时会读到它并给出弃用警告。
        UserDefaults.standard.removeObject(forKey: "SUFeedURL")

        updaterController = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: self,
            userDriverDelegate: self
        )
        // 清掉历史版本通过 -setFeedURL: 留下的值。
        updaterController?.updater.clearFeedURLFromUserDefaults()

        updateFeedURLPreference()
        RemoteServerManager.webSocketPort = UInt16(AppSettings.remoteWebSocketPort)
        RemoteServerManager.pairingPort = UInt16(AppSettings.remotePairingPort)

        NSApp.setActivationPolicy(.accessory)

        setupGlobalHotkey()
        setupKeyMonitor()
        setupAppActiveObserver()
        setupSceneWindowObservers()
        menuModifierObserver = MenuModifierObserver(model: statusMenuModel)

        // 先注册类别、设 delegate，再请求权限。
        // 避免启动早期收到的通知走默认展示行为。
        RemotePairingNotifier.registerCategoryIfNeeded()
        UNUserNotificationCenter.current().delegate = self
        // 启动时自动申请一次通知权限：配对码要靠系统通知送达，
        // 已授权/已拒绝时系统不会重复弹窗。
        RemotePairingNotifier.requestAuthorizationIfNeeded()

        startDiscovery()
        statusMenuModel.pairedHosts = RemoteHostStore.shared.hosts

        // 配对主机增删后刷新状态栏菜单。
        windowObservers.append(
            NotificationCenter.default.addObserver(
                forName: .runProcessRemoteHostsDidChange,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.statusMenuModel.pairedHosts = RemoteHostStore.shared.hosts
            }
        )

        if AppSettings.allowRemoteControl {
            // 之前已开启远程控制：启动时补启动服务端（权限已在上面申请）。
            RemoteServerManager.shared.start()
        }

        if AppSettings.hideWindowOnLaunch {
            // 启动时不创建主窗口，等用户通过快捷键或菜单唤醒时再懒创建。
            // 之前在这里创建一个永不显示窗口，会在打开设置/帮助等界面时
            // 被系统排到左下角，出现异常的空白窗口。
        } else {
            NSApp.activate(ignoringOtherApps: true)
            let session = sessionManager.newSession()
            launchHideGraceDeadline = Date().addingTimeInterval(1.5)

            // 激活与窗口显示都指向下一轮 runloop 再确认一次，
            // 避免从 Xcode 调试或后台启动时窗口被系统/失焦逻辑立刻收起。
            DispatchQueue.main.async { [weak self, weak session] in
                NSApp.activate(ignoringOtherApps: true)
                session?.show()
                self?.launchHideGraceDeadline = Date().addingTimeInterval(1.5)
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                NotificationCenter.default.post(
                    name: NSNotification.Name("FocusTextField"),
                    object: nil
                )
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        NotificationCenter.default.removeObserver(
            self,
            name: NSApplication.didResignActiveNotification,
            object: nil
        )
        NotificationCenter.default.removeObserver(
            self,
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )

        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }

        discoveryTimeoutWork?.cancel()
        discoveryTimeoutWork = nil
        bonjourBrowser?.stop()
        RemoteServerManager.shared.stop()

        sessionManager.removeAll()
        print("RunProcess is exiting")
    }

    /// 运行中再次从 Finder 打开 .app 时保持菜单栏应用身份，并唤出主窗口。
    /// 没有这个方法时，Launch Services 的 reopen 事件可能让应用重新出现 Dock 图标。
    func applicationShouldHandleReopen(_ sender: NSApplication,
                                       hasVisibleWindows flag: Bool) -> Bool {
        sender.setActivationPolicy(.accessory)

        let session: Session
        if let existing = sessionManager.activeSession() {
            session = existing
        } else {
            session = sessionManager.newSession()
        }
        if !flag || !session.isVisible() {
            session.show(isWake: true)
        }
        sender.activate(ignoringOtherApps: true)
        DispatchQueue.main.async { [weak session] in
            sender.setActivationPolicy(.accessory)
            sender.activate(ignoringOtherApps: true)
            if let session, !session.isVisible() {
                session.show(isWake: true)
            }
            NotificationCenter.default.post(
                name: NSNotification.Name("FocusTextField"),
                object: nil
            )
        }
        return false
    }

    // MARK: - Bonjour Browser

    private func startDiscovery() {
        discoveryTimeoutWork?.cancel()
        discoveryTimeoutWork = nil

        discoveryTimedOut = false
        // 重新搜索后立刻把菜单切回「正在搜索…」，不要等下一轮超时。
        publishDiscoveryState()

        bonjourBrowser?.stop()
        bonjourBrowser = BonjourBrowser()
        bonjourBrowser?.onFound = { [weak self] service in
            DispatchQueue.main.async {
                guard let self = self else { return }
                // 已超时：后台仍可发现，但不刷新 UI，等待用户点重新搜索
                guard !self.discoveryTimedOut else { return }

                self.considerDiscoveredService(service)
            }
        }
        bonjourBrowser?.onLost = { [weak self] service in
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard !self.discoveryTimedOut else { return }
                self.discoveredHosts.removeValue(forKey: service.name)
                self.publishDiscoveryState()
            }
        }
        bonjourBrowser?.start()

        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            guard self.discoveredHosts.isEmpty else { return }
            self.discoveryTimedOut = true
            self.publishDiscoveryState()
        }
        discoveryTimeoutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.discoveryTimeout, execute: work)
    }

    /// Bonjour 会把本机自己广播的服务也浏览出来，这里按广播名过滤掉自己。
    ///
    /// 不要用 `resolve` 去比对 IP：解析需要真的连一下服务，会连到自己的
    /// WebSocket 端口，日志里会出现「new connection from 自己」。
    private func considerDiscoveredService(_ service: BonjourBrowser.Service) {
        let localName = RemoteServerManager.bonjourServiceName
        if service.name == localName || service.name.hasPrefix(localName + " (") {
            return
        }
        recordDiscoveredService(service)
    }

    private func recordDiscoveredService(_ service: BonjourBrowser.Service) {
        discoveredHosts[service.name] = service.endpoint

        // 首次发现设备，取消超时
        if !discoveredHosts.isEmpty {
            discoveryTimeoutWork?.cancel()
            discoveryTimeoutWork = nil
        }

        publishDiscoveryState()
    }

    private func publishDiscoveryState() {
        statusMenuModel.discoveredHosts = discoveredHosts.keys.sorted()
        statusMenuModel.discoveryTimedOut = discoveryTimedOut
    }

    /// 手动刷新远程设备列表（远程子菜单里的「重新搜索」）。
    @objc func refreshRemoteDiscovery() {
        discoveredHosts.removeAll()
        startDiscovery()
        publishDiscoveryState()
    }

    // MARK: - Global Hotkey

    private func setupGlobalHotkey() {
        KeyboardShortcuts.onKeyUp(for: .toggleWindow) { [weak self] in
            Task { @MainActor in
                self?.toggleWindow()
            }
        }
    }

    // MARK: - Key Monitor

    private func setupKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }

            // 只关心真正的快捷键修饰键。Caps Lock / Fn / 小键盘等不应让
            // ⌘, ⌘N 之类的快捷键整体失效。
            let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])

            if flags == .command,
               event.charactersIgnoringModifiers?.lowercased() == "w" {
                if let active = self.sessionManager.activeSession() {
                    active.hide()
                } else {
                    self.hideAllWindows()
                }
                return nil
            }

            if flags == .command,
               event.charactersIgnoringModifiers?.lowercased() == "n" {
                self.newWindow()
                return nil
            }

            if flags == .command,
               event.keyCode == 43 || event.charactersIgnoringModifiers == "," {
                self.openSettings()
                return nil
            }

            if flags == .command,
               event.charactersIgnoringModifiers?.lowercased() == "h" {
                self.openHistory()
                return nil
            }

            if flags == .command,
               event.charactersIgnoringModifiers?.lowercased() == "r" {
                self.reRunLastCommand()
                return nil
            }

            if flags == .command,
               event.charactersIgnoringModifiers == "/" {
                self.openHelp()
                return nil
            }
            
            if flags == .command,
               event.charactersIgnoringModifiers?.lowercased() == "u" {
                self.checkForUpdates()
                return nil
            }

            if flags == .command,
               event.charactersIgnoringModifiers?.lowercased() == "q" {
                NSApp.terminate(nil)
                return nil
            }

            return event
        }
    }

    // MARK: - App Active Observer

    private func setupAppActiveObserver() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidResignActive),
            name: NSApplication.didResignActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActive),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    @objc func applicationDidBecomeActive() {
        hasBeenActive = true
        statusMenuModel.pairedHosts = RemoteHostStore.shared.hosts
    }

    @objc func applicationDidResignActive() {
        guard hasBeenActive else { return }
        guard AppSettings.hideOnDeactivate else { return }
        if let deadline = launchHideGraceDeadline, Date() < deadline { return }
        hideAllWindows()
    }

    // MARK: - Actions

    func selectRemoteHost(id: String?) {
        statusMenuModel.activeRemoteHostId = id
        // 强制同步给所有存活的 Session
        for session in sessionManager.allSessions {
            session.viewModel.activeRemoteHostId = id
            session.updateWindowTitle()
        }
    }

    @objc func connectToDiscoveredHost(named name: String) {
        guard let endpoint = discoveredHosts[name] else { return }

        Task {
            do {
                let (host, _) = try await BonjourBrowser.resolve(endpoint)
                let normalized = HostAddress.stripPort(host)

                DispatchQueue.main.async {
                    let alert = NSAlert()
                    alert.messageText = NSLocalizedString("settings.remote.discovered.title", comment: "")
                    alert.informativeText = String(format: NSLocalizedString("settings.remote.discovered.message", comment: ""), normalized)
                    alert.addButton(withTitle: NSLocalizedString("settings.remote.discovered.action", comment: ""))
                    alert.addButton(withTitle: NSLocalizedString("button.cancel", comment: ""))

                    if alert.runModal() == .alertFirstButtonReturn {
                        self.openSettings()
                        NotificationCenter.default.post(name: NSNotification.Name("PreFillRemoteHost"), object: normalized)
                    }
                }
            } catch {
                print("Failed to resolve Bonjour endpoint: \(error)")
            }
        }
    }

    /// 没有系统通知权限时的兜底：直接把验证码弹出来。
    /// 不依赖设置页是否打开，也不依赖 SwiftUI 视图是否已挂载。
    func presentPairingCodeInApp(_ code: String) {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = NSLocalizedString("notification.pairing.title", comment: "")
        alert.informativeText = String(
            format: NSLocalizedString("settings.remote.pairingCodeIs", comment: ""),
            code
        )
        alert.alertStyle = .informational
        alert.addButton(withTitle: NSLocalizedString("button.ok", comment: ""))

        if let window = sessionManager.activeSession()?.window, window.isVisible {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    @objc func newWindow() {
        NSApp.activate(ignoringOtherApps: true)
        _ = sessionManager.newSession()
        NSApp.activate(ignoringOtherApps: true)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            NotificationCenter.default.post(
                name: NSNotification.Name("FocusTextField"),
                object: nil
            )
        }
    }

    @discardableResult
    func createSessionWithCommand(_ command: String, runAsRoot: Bool = false) -> Session {
        let session = sessionManager.newSession()
        session.viewModel.inputText = command
        if runAsRoot {
            session.viewModel.pendingSudoRequest = true
        }

        NSApp.activate(ignoringOtherApps: true)
        session.show()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            NotificationCenter.default.post(
                name: NSNotification.Name("FocusTextField"),
                object: nil
            )
        }
        return session
    }

    @objc func toggleWindow() {
        guard let session = sessionManager.activeSession() else {
            NSApp.activate(ignoringOtherApps: true)
            let session = sessionManager.newSession()
            session.show()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                NotificationCenter.default.post(
                    name: NSNotification.Name("FocusTextField"),
                    object: nil
                )
            }
            return
        }

        if session.isVisible() {
            session.hide()
        } else {
            session.show(isWake: true)
            NSApp.activate(ignoringOtherApps: true)

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                NotificationCenter.default.post(
                    name: NSNotification.Name("FocusTextField"),
                    object: nil
                )
            }
        }
    }

    func hideAllWindows() {
        for session in sessionManager.allSessions {
            session.hide()
        }

        aboutWindow?.orderOut(nil)

        // 设置 / 帮助是 SwiftUI Scene 管理的窗口，按标题找回来一起隐藏。
        for window in NSApp.windows where Self.isSceneChromeWindow(window) {
            window.orderOut(nil)
        }
    }

    /// 设置 / 开发与调试 / 帮助窗口的标题（Scene 创建时用的就是这些本地化串）。
    private static var chromeWindowTitles: [String] {
        [
            NSLocalizedString("window.settings.title", comment: ""),
            NSLocalizedString("window.developer.title", comment: ""),
            NSLocalizedString("window.help.title", comment: "")
        ]
    }

    static func isSceneChromeWindow(_ window: NSWindow) -> Bool {
        chromeWindowTitles.contains(window.title)
    }

    @objc func reRunLastCommand() {
        guard let session = sessionManager.activeSession() else { return }
        guard !session.viewModel.isRunning else { return }

        // 与 ContentView 的「重跑上一条」逻辑保持一致：
        // 从历史里取最近一条，写回输入框并执行。
        let entries = CommandHistory.shared.getAll()
        guard let last = entries.sorted(by: { $0.lastUsed > $1.lastUsed }).first else {
            return
        }
        session.viewModel.inputText = last.command
        session.viewModel.executeCommand(useSudo: false, password: nil) { _ in
            session.viewModel.closeSuggestions()
        }
    }
    
    @objc func openHistory() {
        let session = sessionManager.activeSession() ?? sessionManager.newSession()

        if !session.isVisible() {
            session.show(isWake: true)
        }
        NSApp.activate(ignoringOtherApps: true)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            session.viewModel.showHistoryPanel = true
        }
    }

    @objc func openHelp() {
        presentSceneWindow(id: WindowID.help)
    }

    @objc func openSettings() {
        presentSceneWindow(id: WindowID.settings)
    }

    @objc func openDeveloperSettings() {
        presentSceneWindow(id: WindowID.developer)
    }

    /// 从菜单栏 / 快捷键打开设置、帮助等 Scene 窗口。
    /// 先激活应用再发通知，并在窗口创建后显式置前，
    /// 这样主窗口隐藏且焦点在其他应用时也能正常打开这些页面。
    private func presentSceneWindow(id: String) {
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            NSApp.activate(ignoringOtherApps: true)
            NotificationCenter.default.post(
                name: .runProcessOpenWindow,
                object: id
            )
            self.bringSceneWindowToFront(id: id, attempts: 4)
        }
    }

    private func bringSceneWindowToFront(id: String, attempts: Int) {
        let title: String
        switch id {
        case WindowID.settings:
            title = NSLocalizedString("window.settings.title", comment: "")
        case WindowID.developer:
            title = NSLocalizedString("window.developer.title", comment: "")
        case WindowID.help:
            title = NSLocalizedString("window.help.title", comment: "")
        default:
            return
        }

        if let window = NSApp.windows.first(where: { $0.title == title }) {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        guard attempts > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.bringSceneWindowToFront(id: id, attempts: attempts - 1)
        }
    }

    func reparentAuxiliaryWindows(to parent: NSWindow) {
        // 设置 / 帮助现在由 SwiftUI Scene 管理，只有「关于」还是 AppKit 窗口。
        if let about = aboutWindow, about.parent !== parent {
            about.parent?.removeChildWindow(about)
            parent.addChildWindow(about, ordered: .above)
        }
    }

    /// 设置 / 帮助由 Scene 管理，这里统一监听它们的关闭，把焦点还回当前会话。
    private func setupSceneWindowObservers() {
        let token = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let window = note.object as? NSWindow,
                  Self.isSceneChromeWindow(window),
                  let activeSession = self.sessionManager.activeSession() else { return }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                activeSession.window.makeKey()
                activeSession.viewModel.forceRestoreInputFocus()
            }
        }
        windowObservers.append(token)
    }

    /// 辅助窗口（设置/帮助/关于）是透明且挂在主窗口下的子窗口，
    /// 拖动改变尺寸时阴影容易停在旧位置，这里在每次尺寸变化后重算。
    private func setupWindowShadowObserver(for window: NSWindow) {
        let token = NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification,
            object: window,
            queue: .main
        ) { note in
            (note.object as? NSWindow)?.invalidateShadow()
        }
        windowObservers.append(token)
    }

    private func setupWindowCloseObserver(for window: NSWindow) {
        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            guard let activeSession = self.sessionManager.activeSession() else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                activeSession.window.makeKey()
                activeSession.viewModel.forceRestoreInputFocus()
            }
        }
    }

    @objc func clearHistory() {
        CommandHistory.shared.clearAll()

        let alert = NSAlert()
        alert.messageText = NSLocalizedString("alert.history.cleared.title", comment: "History cleared alert title")
        alert.informativeText = NSLocalizedString("alert.history.cleared.message", comment: "History cleared alert message")
        alert.alertStyle = .informational
        alert.addButton(withTitle: NSLocalizedString("button.ok", comment: "OK button"))
        alert.runModal()
    }

    @objc func openAbout() {
        if let existing = aboutWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)

            if let parentWindow = sessionManager.activeSession()?.window,
               existing.parent !== parentWindow {
                existing.parent?.removeChildWindow(existing)
                parentWindow.addChildWindow(existing, ordered: .above)
            }
            return
        }

        let view = AboutView()
        let hostingController = NSHostingController(rootView: view)

        let window = NSWindow(contentViewController: hostingController)
        window.title = NSLocalizedString("window.about.title", comment: "About window title")
        window.styleMask = [.titled, .closable]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.center()
        window.level = .normal

        aboutWindow = window

        if let parentWindow = sessionManager.activeSession()?.window {
            parentWindow.addChildWindow(window, ordered: .above)
        }

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        setupWindowCloseObserver(for: window)
        setupWindowShadowObserver(for: window)
    }

    @objc func checkForUpdates() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self, let controller = self.updaterController else {
                print("updaterController is not initialized")
                return
            }
            controller.checkForUpdates(nil)
        }
    }

    func updateFeedURLPreference() {
        let defaultFeed: String
        let mirrorFeed: String

        #if BETA
        defaultFeed = "https://github.com/CaoHaoran-Dev/RunProcess/releases/download/beta-appcast/appcast-beta.xml"
        mirrorFeed = "https://downloads.caohaoran.dpdns.org/downloads/runprocess/appcast-beta.xml"
        #else
        defaultFeed = "https://github.com/CaoHaoran-Dev/RunProcess/releases/latest/download/appcast.xml"
        mirrorFeed = "https://downloads.caohaoran.dpdns.org/downloads/runprocess/appcast.xml"
        #endif

        let feedURL: String
        switch AppSettings.updateChannel {
        case .github:
            feedURL = defaultFeed
        case .cloudflare:
            feedURL = mirrorFeed
        case .custom:
            let custom = AppSettings.customUpdateURL.trimmingCharacters(in: .whitespacesAndNewlines)
            feedURL = custom.isEmpty ? defaultFeed : custom
        }

        // 优先用我们自己的 defaults + delegate 提供 feed；SUFeedURL 只作为
        // Info.plist 里的兜底，不再往 UserDefaults 里写。
        AppSettings.updateFeedURL = feedURL
        UserDefaults.standard.removeObject(forKey: "SUFeedURL")
        updaterController?.updater.clearFeedURLFromUserDefaults()
    }

    @objc func quitApp() {
        NSApp.terminate(nil)
    }
}

// MARK: - SPUUpdaterDelegate

extension AppDelegate: SPUUpdaterDelegate {
    func feedURLString(for updater: SPUUpdater) -> String? {
        AppSettings.updateFeedURL
    }

    func updater(_ updater: SPUUpdater,
                 didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
                 error: Error?) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if NSApp.activationPolicy() == .regular {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }
}

// MARK: - SPUStandardUserDriverDelegate

extension AppDelegate: SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool {
        return true
    }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        return immediateFocus
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        if let code = userInfo["pairingCode"] as? String {
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                // 这个原本报错的方法，现在也确保包裹在 BETA 里
                self.presentPairingCodeInApp(code)
            }
        }
        completionHandler()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
