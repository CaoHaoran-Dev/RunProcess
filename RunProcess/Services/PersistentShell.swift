//
//  PersistentShell.swift
//  RunProcess
//
//  Created by Haoran on 2026/9/13.
//

import Foundation
import Darwin

final class PersistentShell {

    struct ShellResult {
        let output: String
        let exitCode: Int32
        let cwd: String
    }

    // MARK: - 定界符

    /// 每次执行前，先发这一行告诉 shell 本轮 marker 是什么。
    private static let markerSetPrefix = "__RP_MARKER_SET__ "
    /// 命令段开始。
    private static let beginDelimiter = "__RP_BEGIN__"
    /// 命令段结束。
    private static let endDelimiter = "__RP_END__"

    // MARK: - State

    private var process: Process?
    private var stdinPipe: Pipe?
    private var stdoutPipe: Pipe?
    private var stderrPipe: Pipe?
    private var ptyMaster: FileHandle?
    private let usesPTY: Bool

    private var outputBuffer = Data()
    private var errorBuffer = Data()

    private var pendingMarker: String?
    private var pendingCompletion: ((Result<ShellResult, Error>) -> Void)?
    private var pendingTimeoutWork: DispatchWorkItem?
    private var pendingOnData: ((Data) -> Void)?
    private var pendingInteractive = false

    private var suppressCrashCallback = false

    private(set) var currentWorkingDirectory: String
    private(set) var isAlive: Bool = false

    private let queue = DispatchQueue(label: "com.runprocess.persistent-shell", qos: .userInitiated)
    private var maxOutputSize: Int { AppSettings.maxOutputSizeBytes }

    var onCrash: (() -> Void)?
    var onCWDChange: ((String) -> Void)?

    init(initialCWD: String, usesPTY: Bool = false) {
        self.currentWorkingDirectory = initialCWD
        self.usesPTY = usesPTY
    }

    deinit {
        stdoutPipe?.fileHandleForReading.readabilityHandler = nil
        stderrPipe?.fileHandleForReading.readabilityHandler = nil
        ptyMaster?.readabilityHandler = nil
        try? ptyMaster?.close()
        if let p = process, p.isRunning {
            // 杀掉整个进程组，防止 shell 里启动的后台任务变成孤儿进程
            let pid = p.processIdentifier
            if pid > 0 {
                kill(-pid, SIGKILL)
            } else {
                p.terminate()
            }
        }
    }

    // MARK: - Start / Stop

    func start(completion: (() -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self = self else { return }
            do {
                try self.startLocked()
            } catch {
                print("Failed to start shell: \(error)")
            }
            DispatchQueue.main.async {
                completion?()
            }
        }
    }

    private func startLocked() throws {
        guard !isAlive else { return }

        // 会话模式只允许 zsh
        let shellPath = AppSettings.resolvedShellPath
        guard (shellPath as NSString).lastPathComponent == "zsh" else {
            throw NSError(domain: "RunProcess", code: -10,
                          userInfo: [NSLocalizedDescriptionKey: "Session mode requires zsh"])
        }

        if usesPTY {
            try startPTYLocked(shellPath: shellPath)
            return
        }

        let task = Process()
        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()

        task.currentDirectoryURL = URL(fileURLWithPath: currentWorkingDirectory)
        task.launchPath = shellPath

        // 只有开关开启时才注入自定义 PATH
        let customPath = AppSettings.customPathEnabled
            ? PathStore.shared.customPathString()
            : ""

        let script = Self.bootstrapScript.replacingOccurrences(
            of: "__RP_CUSTOM_PATH__",
            with: customPath
        )
        task.arguments = ["-l", "-c", script]

        task.standardInput = stdinPipe
        task.standardOutput = stdoutPipe
        task.standardError = stderrPipe

        // ✅ 不再设置 task.environment["PATH"]，让 zsh 自己从 shell 配置里加载 PATH。
        //    否则会覆盖掉用户 .zshrc / .zprofile 里的 PATH。

        self.process = task
        self.stdinPipe = stdinPipe
        self.stdoutPipe = stdoutPipe
        self.stderrPipe = stderrPipe

        stdoutPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            guard let self = self else { return }
            let data = handle.availableData
            guard !data.isEmpty else { return }
            self.queue.async {
                if self.outputBuffer.count + data.count <= self.maxOutputSize {
                    self.outputBuffer.append(data)
                } else {
                    let warningStr = "\n" + NSLocalizedString("output.truncated.warning", comment: "")
                    let tailStr = String(decoding: self.outputBuffer.suffix(100), as: UTF8.self)
                    if !tailStr.contains(warningStr) {
                        self.outputBuffer.append(Data(warningStr.utf8))
                    }
                }
                self.tryExtractResultLocked()
            }
        }

        stderrPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            guard let self = self else { return }
            let data = handle.availableData
            guard !data.isEmpty else { return }
            self.queue.async {
                if self.errorBuffer.count + data.count <= self.maxOutputSize {
                    self.errorBuffer.append(data)
                } else {
                    let warningStr = "\n" + NSLocalizedString("output.truncated.warning", comment: "")
                    let tailStr = String(decoding: self.errorBuffer.suffix(100), as: UTF8.self)
                    if !tailStr.contains(warningStr) {
                        self.errorBuffer.append(Data(warningStr.utf8))
                    }
                }
            }
        }
        
        task.terminationHandler = { [weak self] proc in
            guard let self = self else { return }
            self.queue.async {
                guard self.process === proc else { return }
                self.handleProcessTerminationLocked()
            }
        }

        try task.run()
        let pid = task.processIdentifier
        if pid > 0 { _ = setpgid(pid, pid) }

        isAlive = true
    }

    /// PTY 版本的会话 shell：stdin/stdout/stderr 都接到同一个伪终端。
    private func startPTYLocked(shellPath: String) throws {
        var masterFD: Int32 = -1
        var slaveFD: Int32 = -1
        var window = winsize(ws_row: 24, ws_col: 80, ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&masterFD, &slaveFD, nil, nil, &window) == 0 else {
            let code = errno
            throw NSError(
                domain: NSPOSIXErrorDomain,
                code: Int(code),
                userInfo: [NSLocalizedDescriptionKey: "PTY open failed: \(String(cString: strerror(code)))"])
        }

        // 关闭回显，避免内部定界符和用户命令被 PTY 回显到输出里；
        // 交互式程序会自己设置 raw / termios。
        var attributes = termios()
        if tcgetattr(slaveFD, &attributes) == 0 {
            attributes.c_lflag &= ~tcflag_t(ECHO)
            _ = tcsetattr(slaveFD, TCSANOW, &attributes)
        }

        let task = Process()
        let slaveHandle = FileHandle(fileDescriptor: slaveFD, closeOnDealloc: false)
        let masterHandle = FileHandle(fileDescriptor: masterFD, closeOnDealloc: true)

        task.currentDirectoryURL = URL(fileURLWithPath: currentWorkingDirectory)
        task.launchPath = shellPath

        let customPath = AppSettings.customPathEnabled
            ? PathStore.shared.customPathString()
            : ""
        let script = Self.bootstrapScript.replacingOccurrences(
            of: "__RP_CUSTOM_PATH__",
            with: customPath
        )
        task.arguments = ["-l", "-c", script]
        task.standardInput = slaveHandle
        task.standardOutput = slaveHandle
        task.standardError = slaveHandle

        var environment = ProcessInfo.processInfo.environment
        environment["TERM"] = "xterm-256color"
        environment["COLORTERM"] = "truecolor"
        Self.ensureUTF8Locale(&environment)
        task.environment = environment

        self.process = task
        self.ptyMaster = masterHandle

        masterHandle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self = self, !data.isEmpty else { return }
            self.queue.async {
                guard self.isAlive else { return }
                self.outputBuffer.append(data)
                if self.outputBuffer.count > self.maxOutputSize * 2 {
                    self.outputBuffer.removeFirst(self.outputBuffer.count - self.maxOutputSize)
                }
                if let onData = self.pendingOnData {
                    DispatchQueue.main.async { onData(data) }
                }
                self.tryExtractResultLocked()
            }
        }

        task.terminationHandler = { [weak self] proc in
            guard let self = self else { return }
            self.queue.async {
                guard self.process === proc else { return }
                self.ptyMaster?.readabilityHandler = nil
                try? self.ptyMaster?.close()
                self.ptyMaster = nil
                self.handleProcessTerminationLocked()
            }
        }

        do {
            try task.run()
            let pid = task.processIdentifier
            if pid > 0 { _ = setpgid(pid, pid) }
            close(slaveFD)
            isAlive = true
        } catch {
            close(slaveFD)
            masterHandle.readabilityHandler = nil
            try? masterHandle.close()
            self.ptyMaster = nil
            self.process = nil
            throw error
        }
    }

    private func handleProcessTerminationLocked() {
        isAlive = false
        let completion = pendingCompletion
        pendingCompletion = nil
        pendingMarker = nil
        pendingOnData = nil
        pendingInteractive = false
        pendingTimeoutWork?.cancel()
        pendingTimeoutWork = nil

        let shouldNotify = !suppressCrashCallback
        suppressCrashCallback = false

        if let completion = completion {
            DispatchQueue.main.async {
                completion(.failure(NSError(
                    domain: "RunProcess", code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "会话已结束"])))
            }
        }
        if shouldNotify {
            DispatchQueue.main.async { self.onCrash?() }
        }
    }

    func teardown() {
        let sem = DispatchSemaphore(value: 0)
        queue.async { [weak self] in
            guard let self = self else { sem.signal(); return }
            self.teardownLocked()
            sem.signal()
        }
        sem.wait()
    }

    private func teardownLocked() {
        self.suppressCrashCallback = true
        self.stdoutPipe?.fileHandleForReading.readabilityHandler = nil
        self.stderrPipe?.fileHandleForReading.readabilityHandler = nil
        self.ptyMaster?.readabilityHandler = nil
        try? self.ptyMaster?.close()
        self.ptyMaster = nil

        if let process = self.process, process.isRunning {
            let pid = process.processIdentifier
            if pid > 0 {
                kill(-pid, SIGTERM)
                let deadline = Date().addingTimeInterval(0.2)
                while process.isRunning && Date() < deadline {
                    Thread.sleep(forTimeInterval: 0.02)
                }
                if process.isRunning { kill(-pid, SIGKILL) }
            } else {
                process.terminate()
            }
        }

        self.process = nil
        self.stdinPipe = nil
        self.stdoutPipe = nil
        self.stderrPipe = nil

        self.outputBuffer.removeAll()
        self.errorBuffer.removeAll()
        self.pendingMarker = nil
        self.pendingCompletion = nil
        self.pendingOnData = nil
        self.pendingInteractive = false
        self.pendingTimeoutWork?.cancel()
        self.pendingTimeoutWork = nil

        self.isAlive = false
    }

    func restart() {
        teardown()
        start()
    }

    // MARK: - Execute

    func execute(_ command: String, timeout: TimeInterval,
                 interactive: Bool = false,
                 onData: ((Data) -> Void)? = nil,
                 completion: @escaping (Result<ShellResult, Error>) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }

            let inputHandle: FileHandle? = self.usesPTY
                ? self.ptyMaster
                : self.stdinPipe?.fileHandleForWriting
            guard self.isAlive, let stdin = inputHandle else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(
                        domain: "RunProcess", code: -1,
                        userInfo: [NSLocalizedDescriptionKey: "会话未启动"])))
                }
                return
            }

            guard self.pendingCompletion == nil else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(
                        domain: "RunProcess", code: -2,
                        userInfo: [NSLocalizedDescriptionKey: "会话正忙"])))
                }
                return
            }

            let marker = "__RUNPROCESS_DONE_\(UUID().uuidString)__"
            self.pendingMarker = marker
            self.pendingCompletion = completion
            self.pendingOnData = onData
            self.pendingInteractive = interactive

            self.outputBuffer.removeAll()
            self.errorBuffer.removeAll()

            // 整段命令用定界符包起来，由 bootstrap 读到 __RP_END__ 后一次性 eval，
            // 从而支持 for / if / case / heredoc 等跨行结构。
            let payload = """
            \(Self.markerSetPrefix)\(marker)
            \(Self.beginDelimiter)
            \(command)
            \(Self.endDelimiter)

            """

            guard let data = payload.data(using: .utf8) else {
                self.pendingCompletion = nil
                self.pendingMarker = nil
                DispatchQueue.main.async {
                    completion(.failure(NSError(
                        domain: "RunProcess", code: -3,
                        userInfo: [NSLocalizedDescriptionKey: "命令编码失败"])))
                }
                return
            }

            do {
                try stdin.write(contentsOf: data)
            } catch {
                self.pendingCompletion = nil
                self.pendingMarker = nil
                DispatchQueue.main.async { completion(.failure(error)) }
                return
            }

            if timeout.isFinite && timeout > 0 {
                let timeoutWork = DispatchWorkItem { [weak self] in
                    self?.handleTimeout(timeout: timeout)
                }
                self.pendingTimeoutWork = timeoutWork
                self.queue.asyncAfter(deadline: .now() + timeout, execute: timeoutWork)
            }
        }
    }

    /// 交互式 PTY 会话的键盘输入。
    func writeInput(_ data: Data) {
        guard usesPTY else { return }
        queue.async { [weak self] in
            guard let self = self, let master = self.ptyMaster else { return }
            try? master.write(contentsOf: data)
        }
    }

    /// 运行时检测到命令开始使用终端控制序列时，把当前命令切换为交互模式：
    /// 取消超时并保留原始输出给终端视图。
    func markCurrentCommandInteractive() {
        queue.async { [weak self] in
            guard let self = self, self.pendingCompletion != nil else { return }
            self.pendingInteractive = true
            self.pendingTimeoutWork?.cancel()
            self.pendingTimeoutWork = nil
        }
    }

    func resize(cols: Int, rows: Int) {
        guard usesPTY, cols > 0, rows > 0 else { return }
        queue.async { [weak self] in
            guard let self = self, let master = self.ptyMaster else { return }
            var window = winsize(
                ws_row: UInt16(clamping: rows),
                ws_col: UInt16(clamping: cols),
                ws_xpixel: 0,
                ws_ypixel: 0
            )
            _ = ioctl(master.fileDescriptor, TIOCSWINSZ, &window)
            if let pid = self.process?.processIdentifier, pid > 0 {
                kill(-pid, SIGWINCH)
            }
        }
    }

    /// 中断当前正在执行的命令（发送 Ctrl-C）。
    /// 与 `handleTimeout` 不同：不会杀掉并重建 shell，只打断前台命令。
    /// 若没有正在执行的任务，调用无副作用。
    func interruptCurrentCommand() {
        queue.async { [weak self] in
            guard let self = self else { return }
            guard self.pendingCompletion != nil else { return }
            let stdin: FileHandle? = self.usesPTY
                ? self.ptyMaster
                : self.stdinPipe?.fileHandleForWriting
            guard let stdin = stdin else { return }
            try? stdin.write(contentsOf: Data([0x03]))
        }
    }

    // MARK: - Result extraction

    private func tryExtractResultLocked() {
        guard let marker = pendingMarker else { return }

        let markerBytes = Data((marker + ":").utf8)
        guard let range = outputBuffer.range(of: markerBytes) else { return }

        let afterMarker = range.upperBound
        guard let lineEndOffset = outputBuffer[afterMarker...].firstIndex(of: 0x0A) else { return }
        let payload = outputBuffer[afterMarker..<lineEndOffset]
        let payloadStr = (String(data: payload, encoding: .utf8) ?? "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "\r\n"))

        let parts = payloadStr.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, let exitCode = Int32(parts[0]) else { return }
        let cwd = String(parts[1])

        var output = String(data: outputBuffer[..<range.lowerBound], encoding: .utf8) ?? ""
        if usesPTY {
            output = output
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
        }
        while output.hasSuffix("\n") { output.removeLast() }

        let errText = String(data: errorBuffer, encoding: .utf8) ?? ""
        if !errText.isEmpty {
            output += (output.isEmpty ? "" : "\n") + errText.trimmingCharacters(in: .newlines)
        }
        if pendingInteractive {
            output = ""
        }

        pendingMarker = nil
        pendingOnData = nil
        pendingInteractive = false
        let completion = pendingCompletion
        pendingCompletion = nil
        pendingTimeoutWork?.cancel()
        pendingTimeoutWork = nil

        currentWorkingDirectory = cwd
        DispatchQueue.main.async { self.onCWDChange?(cwd) }

        let result = ShellResult(output: output, exitCode: exitCode, cwd: cwd)

        DispatchQueue.main.async {
            if exitCode == 0 {
                completion?(.success(result))
            } else {
                let message = output.isEmpty ? "退出码: \(exitCode)" : output
                completion?(.failure(NSError(
                    domain: "RunProcess", code: Int(exitCode),
                    userInfo: [NSLocalizedDescriptionKey: message])))
            }
        }
    }

    // MARK: - Timeout

    private func handleTimeout(timeout: TimeInterval) {
        guard pendingCompletion != nil else { return }

        let stdin: FileHandle? = usesPTY
            ? ptyMaster
            : stdinPipe?.fileHandleForWriting
        if let stdin = stdin {
            try? stdin.write(contentsOf: Data([0x03]))
        }

        queue.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self = self else { return }
            guard self.pendingCompletion != nil else { return }

            self.pendingMarker = nil
            self.pendingOnData = nil
            self.pendingInteractive = false
            let completion = self.pendingCompletion
            self.pendingCompletion = nil
            self.pendingTimeoutWork?.cancel()
            self.pendingTimeoutWork = nil

            let format = NSLocalizedString("error.timeout.short", comment: "")
            let error = NSError(
                domain: "RunProcess", code: 15,
                userInfo: [NSLocalizedDescriptionKey:
                    String(format: format, Int(timeout))])

            self.suppressCrashCallback = true
            self.teardownLocked()
            do {
                try self.startLocked()
            } catch {
                print("Failed to restart shell after timeout: \(error)")
            }

            DispatchQueue.main.async { completion?(.failure(error)) }
        }
    }

    // MARK: - Bootstrap

    private static let bootstrapScript = """
    if [ -f ~/.zshrc ]; then
        source ~/.zshrc
    fi
    if [ -n "__RP_CUSTOM_PATH__" ]; then
        export PATH="$PATH:__RP_CUSTOM_PATH__"
    fi
    unsetopt PROMPT_SP 2>/dev/null
    unsetopt PROMPT_CR 2>/dev/null
    PROMPT=''
    RPROMPT=''
    PS1=''
    unsetopt INC_APPEND_HISTORY 2>/dev/null
    unsetopt SHARE_HISTORY 2>/dev/null
    setopt NO_HIST_VERIFY 2>/dev/null

    __rp_marker=''
    while IFS= read -r __rp_line; do
        case "$__rp_line" in
            __RP_MARKER_SET__*)
                __rp_marker="${__rp_line#__RP_MARKER_SET__ }"
                ;;
            __RP_BEGIN__)
                __rp_script=''
                while IFS= read -r __rp_line; do
                    [ "$__rp_line" = "__RP_END__" ] && break
                    __rp_script+="$__rp_line"$'\\n'
                done
                eval "$__rp_script"
                __rp_exit=$?
                printf '\\n%s:%d:%s\\n' "$__rp_marker" "$__rp_exit" "$(pwd)"
                ;;
        esac
    done
    """

    /// PTY 文本输入输出按 UTF-8 处理；系统未配置 UTF-8 locale 时补一个默认值。
    private static func ensureUTF8Locale(_ environment: inout [String: String]) {
        let localeKeys = ["LC_ALL", "LC_CTYPE", "LANG"]
        let hasUTF8 = localeKeys.contains { key in
            let value = (environment[key] ?? "").lowercased()
            return value.contains("utf-8") || value.contains("utf8")
        }
        if !hasUTF8 {
            environment["LANG"] = "en_US.UTF-8"
        }
    }
}
