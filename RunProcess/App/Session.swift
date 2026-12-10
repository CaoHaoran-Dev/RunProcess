//
//  Session.swift
//  RunProcess
//
//  Created by Haoran on 2026/9/13.
//

internal import AppKit
import SwiftUI

class BorderlessWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class Session {
    let id = UUID()
    let window: NSWindow
    let viewModel: CommandViewModel
    let sudoAuth: SudoAuthManager

    private(set) var persistentShell: PersistentShell?
    let usesSessionMode: Bool
    private(set) var currentWorkingDirectory: String
    private let baseTitle: String

    private var willCloseObserver: NSObjectProtocol?
    private var didBecomeKeyObserver: NSObjectProtocol?
    private var hasShown = false

    /// 本地非 session 执行时持有的进程，用于取消。
    private var activeTask: Process?
    private let activeTaskLock = NSLock()

    /// 远程执行器，用于取消当前远程命令。
    private var activeRemoteExecutor: RemoteExecutor?
    private let remoteExecutorLock = NSLock()

    var onClose: (() -> Void)?
    var onBecomeKey: (() -> Void)?

    init(usesSessionMode: Bool) {
        let effectiveSessionMode = usesSessionMode && AppSettings.isZshShell

        self.usesSessionMode = effectiveSessionMode
        self.sudoAuth = SudoAuthManager()

        let initialCWD = AppSettings.resolvedWorkingDirectory
        self.currentWorkingDirectory = initialCWD
        self.baseTitle = effectiveSessionMode
            ? NSLocalizedString("window.title.session", comment: "Session window title")
            : "RunProcess"

        let viewModel = CommandViewModel()
        viewModel.usesSessionMode = effectiveSessionMode
        self.viewModel = viewModel

        let contentView = ContentView(viewModel: viewModel)
        let hostingController = NSHostingController(rootView: contentView)

        let initialHeight: CGFloat = (AppSettings.mainUIMode == .lite) ? 56 : 140
        let window = BorderlessWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: initialHeight),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hostingController
        window.title = baseTitle
        window.isReleasedWhenClosed = false

        if AppSettings.mainUIMode == .lite {
            window.styleMask = [.borderless, .fullSizeContentView, .resizable]
            window.isMovableByWindowBackground = true
            window.minSize = NSSize(width: 400, height: 56)
        } else {
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.minSize = NSSize(width: 520, height: 140)
        }

        window.isMovableByWindowBackground = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .normal
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        self.window = window
        viewModel.session = self

        if effectiveSessionMode {
            let shell = PersistentShell(initialCWD: initialCWD)
            shell.onCWDChange = { [weak self] cwd in
                self?.currentWorkingDirectory = cwd
                self?.updateWindowTitle()
            }
            shell.onCrash = { [weak self] in self?.handleShellCrash() }
            self.persistentShell = shell
            shell.start()
        }

        viewModel.executeHandler = { [weak self] command, isWorkflow, useSudo, password, onOutput, completion in
            self?.execute(command: command,
                          isWorkflow: isWorkflow,
                          useSudo: useSudo,
                          password: password,
                          onOutput: onOutput,
                          completion: completion)
        }
        viewModel.cancelHandler = { [weak self] in self?.cancelExecution() }
    }

    func observeWindow(manager: SessionManager) {
        willCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in
            guard let self = self, self.hasShown else { return }
            // 先收起补全面板，断开 panel → viewModel 的引用环，再交给 manager 移除。
            self.viewModel.closeSuggestions()
            self.onClose?()
        }

        didBecomeKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            self.onBecomeKey?()
            (NSApp.delegate as? AppDelegate)?.reparentAuxiliaryWindows(to: self.window)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                self.viewModel.forceRestoreInputFocus()
            }
        }
    }

    deinit {
        if let token = willCloseObserver { NotificationCenter.default.removeObserver(token) }
        if let token = didBecomeKeyObserver { NotificationCenter.default.removeObserver(token) }
        persistentShell?.teardown()
        sudoAuth.revoke()
        activeTaskLock.lock()
        if let task = activeTask, task.isRunning {
            Self.killProcessGroup(task)
        }
        activeTask = nil
        activeTaskLock.unlock()
    }

    // MARK: - Frame Calculation (Multi-Display Support)

    static func calculateSafeFrame(screenRect: NSRect, windowWidth: CGFloat, windowHeight: CGFloat) -> NSRect {
        var safeX = screenRect.midX - (windowWidth / 2)
        var safeY = screenRect.maxY - (screenRect.height / 4) - (windowHeight / 2)
        safeX = max(screenRect.minX + 20, min(safeX, screenRect.maxX - windowWidth - 20))
        if safeY + windowHeight > screenRect.maxY - 40 { safeY = screenRect.maxY - 40 - windowHeight }
        if safeY < screenRect.minY + 20 { safeY = screenRect.minY + 20 }
        return NSRect(x: safeX, y: safeY, width: windowWidth, height: windowHeight)
    }

    static func screenUnderMouse() -> NSScreen? {
        NSScreen.screens.first {
            NSMouseInRect(NSEvent.mouseLocation, $0.frame, false)
        } ?? NSScreen.main
    }

    private func placeWindow(on screen: NSScreen?) {
        guard let screen = screen else { return }
        let screenRect = screen.visibleFrame
        let height = window.frame.height > 0
            ? window.frame.height
            : ((AppSettings.mainUIMode == .lite) ? 56 : 140)
        let newFrame = Session.calculateSafeFrame(
            screenRect: screenRect,
            windowWidth: 600,
            windowHeight: height
        )
        window.setFrame(newFrame, display: false)
    }

    private func placeOnFocusScreenOnCreate() {
        placeWindow(on: Session.screenUnderMouse())
    }

    private func moveToFocusScreenOnWake() {
        guard let screen = Session.screenUnderMouse() else { return }
        if screen.visibleFrame.contains(window.frame) { return }
        let screenRect = screen.visibleFrame
        let height = window.frame.height > 0
            ? window.frame.height
            : ((AppSettings.mainUIMode == .lite) ? 56 : 140)
        let newFrame = Session.calculateSafeFrame(
            screenRect: screenRect,
            windowWidth: 600,
            windowHeight: height
        )
        window.setFrame(newFrame, display: true)
    }

    /// 改尺寸后立刻让系统重算阴影。
    /// 透明窗口（isOpaque = false + 清空背景）在 frame 变化时阴影不会自动跟随，
    /// 会停在旧位置，表现为缩放/高度变化时阴影错位。
    private func applyFrame(_ frame: NSRect) {
        window.setFrame(frame, display: true)
        window.invalidateShadow()
    }

    // MARK: - Window Management

    func setContentWidth(_ width: CGFloat) {
        guard let contentView = window.contentView else { return }
        let currentWidth = contentView.frame.width
        guard abs(currentWidth - width) > 1 else { return }

        var frame = window.frame
        let delta = width - currentWidth
        frame.size.width += delta
        frame.origin.x -= delta / 2
        applyFrame(frame)
    }

    func setContentHeight(_ height: CGFloat) {
        guard let contentView = window.contentView else { return }
        let currentHeight = contentView.frame.height
        guard abs(currentHeight - height) > 1 else { return }

        var frame = window.frame
        let delta = height - currentHeight
        frame.size.height += delta
        frame.origin.y -= delta
        applyFrame(frame)
    }
    
    // MARK: - Window Management

    // 👇 新增：动态切换 Classic / Lite 窗口样式
    func updateUIMode() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let window = self.window
            let mode = AppSettings.mainUIMode

            if mode == .lite {
                // 切换到 Lite：无边框
                window.styleMask = [.borderless, .fullSizeContentView, .resizable]
                window.isMovableByWindowBackground = true
                window.minSize = NSSize(width: 400, height: 56)
            } else {
                // 切换到 Classic：带标题栏
                window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
                window.titlebarAppearsTransparent = true
                window.minSize = NSSize(width: 520, height: 140)
            }
            window.title = self.baseTitle
            window.invalidateShadow()
        }
    }

    // MARK: - Execute (路由中心)

    private func execute(command: String,
                         isWorkflow: Bool,
                         useSudo: Bool,
                         password: String?,
                         onOutput: ((String) -> Void)?,
                         completion: @escaping (Result<String, Error>) -> Void) {

        if let hostId = viewModel.activeRemoteHostId,
           let host = RemoteHostStore.shared.get(id: hostId) {
            
            print("🌐 [Session.execute] 路由结论：执行【远程主机】 - \(host.name) (\(host.host))")

            // root 执行的命令在客户端拼好，服务端只负责鉴权、超时和取消。
            let kind: RemoteExecPayload.Kind = useSudo ? .sudo : .command
            let remoteCommand = useSudo ? RemoteCommandComposer.rootCommand(command) : command
            let timeout = AppSettings.remoteCommandTimeout

            let executor = RemoteExecutor()
            remoteExecutorLock.withLock { activeRemoteExecutor = executor }

            Task {
                do {
                    let output = try await executor.execute(
                        command: remoteCommand,
                        on: host,
                        kind: kind,
                        timeout: timeout,
                        validationCommand: command,
                        onOutput: { data in
                            guard let onOutput else { return }
                            let text = String(decoding: data, as: UTF8.self)
                            DispatchQueue.main.async { onOutput(text) }
                        }
                    )
                    remoteExecutorLock.withLock {
                        if activeRemoteExecutor === executor { activeRemoteExecutor = nil }
                    }
                    DispatchQueue.main.async { completion(.success(output)) }
                } catch {
                    remoteExecutorLock.withLock {
                        if activeRemoteExecutor === executor { activeRemoteExecutor = nil }
                    }
                    DispatchQueue.main.async { completion(.failure(error)) }
                }
            }
            return
        } else {
            print("💻 [Session.execute] 路由结论：执行【本地】")
        }

        if useSudo {
            guard let password = password else {
                completion(.failure(NSError(domain: "RunProcess", code: -1, userInfo: [NSLocalizedDescriptionKey: NSLocalizedString("error.sudo.missing.password", comment: "")])))
                return
            }
            sudoAuth.executeSudo(command, password: password, timeout: 10.0, completion: completion)
        } else if usesSessionMode, let shell = persistentShell {
            shell.execute(command, timeout: 10.0) { result in
                switch result {
                case .success(let r): completion(.success(r.output))
                case .failure(let e): completion(.failure(e))
                }
            }
        } else {
            executeWithSelectedShell(command, timeout: 10.0, completion: completion)
        }
    }

    private func executeWithSelectedShell(_ command: String, timeout: TimeInterval,
                                          completion: @escaping (Result<String, Error>) -> Void) {
        let shellPath = AppSettings.resolvedShellPath
        let cwd = AppSettings.resolvedWorkingDirectory

        let task = Process()
        let outPipe = Pipe()
        let errPipe = Pipe()

        task.executableURL = URL(fileURLWithPath: shellPath)
        task.currentDirectoryURL = URL(fileURLWithPath: cwd)

        // 用单引号包裹自定义路径，避免含空格时被拆成多个 PATH 段。
        var script = command
        if AppSettings.isZshShell && AppSettings.customPathEnabled {
            let extra = PathStore.shared.customPathString()
            if !extra.isEmpty {
                let escaped = extra.replacingOccurrences(of: "'", with: "'\\''")
                script = "export PATH=\"$PATH:'\(escaped)'\"; \(command)"
            }
        }

        task.arguments = ["-l", "-c", script]
        task.standardOutput = outPipe
        task.standardError = errPipe

        let bufferLock = NSLock()
        var outputData = Data()
        var errorData = Data()

        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            bufferLock.lock()
            outputData.append(data)
            bufferLock.unlock()
        }

        errPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            bufferLock.lock()
            errorData.append(data)
            bufferLock.unlock()
        }

        // 超时：杀整个进程组，而不是只杀主进程。
        let timeoutWork = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            Self.killProcessGroup(task)
            _ = self // 保持 self 捕获语义明确
        }
        DispatchQueue.global(qos: .default).asyncAfter(deadline: .now() + timeout, execute: timeoutWork)

        // 持有当前 task，供 cancelExecution 取消。
        activeTaskLock.lock()
        activeTask = task
        activeTaskLock.unlock()

        task.terminationHandler = { proc in
            timeoutWork.cancel()

            // 先摘 handler，再读尾巴，避免双重读取竞争。
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil

            let outTail = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errTail = errPipe.fileHandleForReading.readDataToEndOfFile()

            bufferLock.lock()
            if !outTail.isEmpty { outputData.append(outTail) }
            if !errTail.isEmpty { errorData.append(errTail) }
            let outStr = String(data: outputData, encoding: .utf8) ?? ""
            let errStr = String(data: errorData, encoding: .utf8) ?? ""
            bufferLock.unlock()

            var combined = outStr
            if !errStr.isEmpty {
                combined += (combined.isEmpty ? "" : "\n") + errStr
            }
            combined = combined.trimmingCharacters(in: .newlines)

            let status = proc.terminationStatus
            DispatchQueue.main.async {
                if status == 0 {
                    completion(.success(combined))
                } else {
                    let message = combined.isEmpty
                        ? "exit code: \(status)"
                        : combined
                    completion(.failure(NSError(
                        domain: "RunProcess",
                        code: Int(status),
                        userInfo: [NSLocalizedDescriptionKey: message])))
                }
            }
        }

        do {
            try task.run()
            let pid = task.processIdentifier
            if pid > 0 {
                _ = setpgid(pid, pid)
            }
        } catch {
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            timeoutWork.cancel()
            activeTaskLock.lock()
            if activeTask === task { activeTask = nil }
            activeTaskLock.unlock()
            completion(.failure(error))
        }
    }

    private func cancelExecution() {
        // 0. 远程：发 cancel，让远端杀进程组。
        let remote = remoteExecutorLock.withLock { () -> RemoteExecutor? in
            let executor = activeRemoteExecutor
            activeRemoteExecutor = nil
            return executor
        }
        remote?.cancel()

        // 1. 本地非 session：杀自己持有的进程组。
        activeTaskLock.lock()
        let task = activeTask
        activeTask = nil
        activeTaskLock.unlock()
        if let task = task, task.isRunning {
            Self.killProcessGroup(task)
        }

        // 2. sudo：只取消本窗口自己的那一次执行。
        sudoAuth.cancel()

        // 3. session 模式：向持久 shell 发中断。
        if usesSessionMode, let shell = persistentShell {
            shell.interruptCurrentCommand()
        }
    }

    private static func killProcessGroup(_ task: Process) {
        let pid = task.processIdentifier
        if pid > 0 {
            kill(-pid, SIGTERM)
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) {
                kill(-pid, SIGKILL)
            }
        } else if task.isRunning {
            task.terminate()
        }
    }

    private func handleShellCrash() {
        guard usesSessionMode else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.viewModel.showSessionResetNotice()

            let cwd = AppSettings.resolvedWorkingDirectory
            let shell = PersistentShell(initialCWD: cwd)
            shell.onCWDChange = { [weak self] cwd in
                self?.currentWorkingDirectory = cwd
                self?.updateWindowTitle()
            }
            shell.onCrash = { [weak self] in self?.handleShellCrash() }
            self.persistentShell = shell
            shell.start()
        }
    }

    func updateWindowTitle() {
        var titleParts: [String] = [baseTitle]

        if let hostId = viewModel.activeRemoteHostId,
           let host = RemoteHostStore.shared.get(id: hostId) {
            titleParts.append("🌐 \(host.name)")
        }

        if usesSessionMode {
            let displayCWD = (currentWorkingDirectory as NSString).abbreviatingWithTildeInPath
            titleParts.append("— \(displayCWD)")
        }

        window.title = titleParts.joined(separator: " ")
    }

    func show(isWake: Bool = false) {
        let wasShown = hasShown
        hasShown = true

        if !wasShown {
            placeOnFocusScreenOnCreate()
        } else if isWake {
            moveToFocusScreenOnWake()
        }

        window.makeKeyAndOrderFront(nil)
    }

    func hide() {
        window.orderOut(nil)
    }

    func isVisible() -> Bool {
        window.isVisible
    }
}
