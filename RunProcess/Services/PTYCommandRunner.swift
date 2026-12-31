//
//  PTYCommandRunner.swift
//  RunProcess
//
//  通过伪终端（PTY）执行一次本地命令。
//  与管道执行相比，子进程的 stdin / stdout / stderr 都是真正的 TTY，
//  需要终端能力的命令（颜色、进度、isatty 检测等）可以正常工作。
//

import Foundation
import Darwin

nonisolated final class PTYCommandRunner: @unchecked Sendable {
    static let shared = PTYCommandRunner()

    /// 单次执行的句柄，用于取消。
    final class Execution: @unchecked Sendable {
        fileprivate let token = UUID()
        fileprivate var run: Run?

        /// 向 PTY 写入键盘输入。
        func write(_ data: Data) {
            run?.write(data)
        }

        /// 调整 PTY 窗口大小（行列数）。
        func resize(cols: Int, rows: Int) {
            run?.resize(cols: cols, rows: rows)
        }

        /// 运行时检测到交互输出后切到交互模式并取消超时。
        func markInteractive() {
            run?.markInteractive()
        }
    }

    private let lock = NSLock()
    private var runs: [UUID: Run] = [:]

    private init() {}

    // MARK: - Public

    @discardableResult
    func execute(_ input: String,
                 shellPath: String,
                 workingDirectory: String,
                 extraPath: String,
                 initialCols: Int = 80,
                 initialRows: Int = 24,
                 timeout: TimeInterval = 10.0,
                 maxOutputSize: Int = 10 * 1024 * 1024,
                 onOutput: ((String) -> Void)? = nil,
                 onData: ((Data) -> Void)? = nil,
                 completion: @escaping (Result<String, Error>) -> Void) -> Execution {
        let execution = Execution()
        let token = execution.token

        var masterFD: Int32 = -1
        var slaveFD: Int32 = -1
        var window = winsize(
            ws_row: UInt16(clamping: max(1, initialRows)),
            ws_col: UInt16(clamping: max(1, initialCols)),
            ws_xpixel: 0,
            ws_ypixel: 0
        )
        guard openpty(&masterFD, &slaveFD, nil, nil, &window) == 0 else {
            let code = errno
            let message = String(cString: strerror(code))
            let error = NSError(
                domain: NSPOSIXErrorDomain,
                code: Int(code),
                userInfo: [NSLocalizedDescriptionKey: String(
                    format: NSLocalizedString("error.pty.open", comment: ""),
                    message
                )])
            DispatchQueue.main.async { completion(.failure(error)) }
            return execution
        }

        let task = Process()
        let slaveHandle = FileHandle(fileDescriptor: slaveFD, closeOnDealloc: false)
        task.executableURL = URL(fileURLWithPath: shellPath)
        task.currentDirectoryURL = URL(fileURLWithPath: workingDirectory)
        task.arguments = ["-l", "-c", Self.script(for: input, extraPath: extraPath)]
        task.standardInput = slaveHandle
        task.standardOutput = slaveHandle
        task.standardError = slaveHandle

        var environment = ProcessInfo.processInfo.environment
        environment["TERM"] = "xterm-256color"
        environment["COLORTERM"] = "truecolor"
        Self.ensureUTF8Locale(&environment)
        task.environment = environment

        let masterHandle = FileHandle(fileDescriptor: masterFD, closeOnDealloc: true)
        let run = Run(
            token: token,
            task: task,
            masterHandle: masterHandle,
            timeout: timeout,
            maxOutputSize: maxOutputSize,
            onOutput: onOutput,
            onData: onData,
            completion: completion,
            onFinish: { [weak self] token in self?.remove(token) }
        )
        execution.run = run
        run.attachHandlers()
        lock.withLock { runs[token] = run }

        do {
            try task.run()
            let pid = task.processIdentifier
            if pid > 0 { _ = setpgid(pid, pid) }
            close(slaveFD)
            run.armTimeout()
        } catch {
            close(slaveFD)
            run.fail(error)
        }
        return execution
    }

    /// 取消指定的一次执行。若该执行已结束，调用无副作用。
    func cancel(_ execution: Execution) {
        let run: Run? = lock.withLock { runs[execution.token] }
        run?.cancel()
    }

    func cancelAll() {
        let all: [Run] = lock.withLock { Array(runs.values) }
        all.forEach { $0.cancel() }
    }

    private func remove(_ token: UUID) {
        lock.withLock { _ = runs.removeValue(forKey: token) }
    }

    // MARK: - Script

    private static func script(for command: String, extraPath: String) -> String {
        guard !extraPath.isEmpty else { return command }
        let escaped = extraPath.replacingOccurrences(of: "'", with: "'\\''")
        return "export PATH=\"$PATH:'\(escaped)'\"; \(command)"
    }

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

// MARK: - 单次执行状态

private nonisolated final class Run: @unchecked Sendable {
    private let token: UUID
    private let task: Process
    private let masterHandle: FileHandle
    private let timeout: TimeInterval
    private let maxOutputSize: Int
    private let onOutput: ((String) -> Void)?
    private let onData: ((Data) -> Void)?
    private let completion: (Result<String, Error>) -> Void
    private let onFinish: (UUID) -> Void

    private let queue = DispatchQueue(label: "com.runprocess.pty.run", qos: .userInitiated)
    private var output = Data()
    private var truncated = false
    private var timedOut = false
    private var cancelled = false
    private var interactive = false
    private var eof = false
    private var exited = false
    private var exitStatus: Int32 = 0
    private var finished = false
    private var timeoutWork: DispatchWorkItem?
    private var drainWork: DispatchWorkItem?

    init(token: UUID,
         task: Process,
         masterHandle: FileHandle,
         timeout: TimeInterval,
         maxOutputSize: Int,
         onOutput: ((String) -> Void)?,
         onData: ((Data) -> Void)?,
         completion: @escaping (Result<String, Error>) -> Void,
         onFinish: @escaping (UUID) -> Void) {
        self.token = token
        self.task = task
        self.masterHandle = masterHandle
        self.timeout = timeout
        self.maxOutputSize = maxOutputSize
        self.onOutput = onOutput
        self.onData = onData
        self.completion = completion
        self.onFinish = onFinish
    }

    func attachHandlers() {
        masterHandle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self else { return }
            self.queue.async {
                guard !self.finished else { return }
                if data.isEmpty {
                    self.eof = true
                    handle.readabilityHandler = nil
                    self.maybeFinish()
                } else {
                    self.append(data)
                }
            }
        }

        task.terminationHandler = { [weak self] process in
            guard let self else { return }
            self.queue.async {
                guard !self.finished else { return }
                self.exited = true
                self.exitStatus = process.terminationStatus
                self.timeoutWork?.cancel()
                self.timeoutWork = nil
                self.maybeFinish()
                if !self.eof {
                    // 给 master 端一点时间把子进程退出前写的数据读完；
                    // 后台进程可能仍握着 slave，不能无限等 EOF。
                    let drain = DispatchWorkItem { [weak self] in
                        self?.queue.async { self?.finish() }
                    }
                    self.drainWork = drain
                    DispatchQueue.global(qos: .userInitiated).asyncAfter(
                        deadline: .now() + 0.05,
                        execute: drain
                    )
                }
            }
        }
    }

    func armTimeout() {
        guard timeout.isFinite, timeout > 0 else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.queue.async {
                guard !self.finished, !self.exited, !self.timedOut, !self.interactive else { return }
                self.timedOut = true
                self.killProcessGroup()
            }
        }
        timeoutWork = work
        DispatchQueue.global(qos: .userInitiated).asyncAfter(
            deadline: .now() + timeout,
            execute: work
        )
    }

    func markInteractive() {
        queue.async {
            guard !self.finished, !self.exited else { return }
            self.interactive = true
            self.timeoutWork?.cancel()
            self.timeoutWork = nil
        }
    }

    func cancel() {
        queue.async {
            guard !self.finished, !self.exited else { return }
            self.cancelled = true
            self.timeoutWork?.cancel()
            self.timeoutWork = nil
            self.killProcessGroup()
        }
    }

    func fail(_ error: Error) {
        queue.async {
            guard !self.finished else { return }
            self.finished = true
            self.timeoutWork?.cancel()
            self.drainWork?.cancel()
            self.masterHandle.readabilityHandler = nil
            try? self.masterHandle.close()
            let completion = self.completion
            let onFinish = self.onFinish
            let token = self.token
            DispatchQueue.main.async { completion(.failure(error)) }
            onFinish(token)
        }
    }

    func write(_ data: Data) {
        queue.async {
            guard !self.finished, !self.exited, !data.isEmpty else { return }
            try? self.masterHandle.write(contentsOf: data)
        }
    }

    func resize(cols: Int, rows: Int) {
        guard cols > 0, rows > 0 else { return }
        queue.async {
            guard !self.finished, !self.exited else { return }
            var window = winsize(
                ws_row: UInt16(clamping: rows),
                ws_col: UInt16(clamping: cols),
                ws_xpixel: 0,
                ws_ypixel: 0
            )
            _ = ioctl(self.masterHandle.fileDescriptor, TIOCSWINSZ, &window)
            let pid = self.task.processIdentifier
            if pid > 0 {
                kill(-pid, SIGWINCH)
            }
        }
    }

    private func append(_ data: Data) {
        guard !data.isEmpty else { return }
        if !truncated, output.count + data.count <= maxOutputSize {
            output.append(data)
        } else if !truncated {
            truncated = true
            let text = "\n" + NSLocalizedString("output.truncated.warning", comment: "")
            output.append(Data(text.utf8))
        }
        if !truncated, let onOutput {
            let text = String(decoding: data, as: UTF8.self)
            DispatchQueue.main.async { onOutput(text) }
        }
        if !truncated, let onData {
            DispatchQueue.main.async { onData(data) }
        }
    }

    private func maybeFinish() {
        guard exited, eof else { return }
        finish()
    }

    private func finish() {
        guard !finished, exited else { return }
        finished = true
        timeoutWork?.cancel()
        timeoutWork = nil
        drainWork?.cancel()
        drainWork = nil
        masterHandle.readabilityHandler = nil
        try? masterHandle.close()

        let text = Self.normalize(output)
        let result: Result<String, Error>
        if timedOut {
            let message = String(
                format: NSLocalizedString("error.timeout", comment: ""),
                Int(timeout)
            )
            result = .failure(NSError(
                domain: "RunProcess",
                code: 15,
                userInfo: [NSLocalizedDescriptionKey: message]))
        } else if cancelled {
            result = .failure(NSError(
                domain: "RunProcess",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey:
                    NSLocalizedString("output.cancelled", comment: "")]))
        } else if exitStatus == 0 {
            result = .success(text)
        } else {
            let message = text.isEmpty
                ? String(
                    format: NSLocalizedString("error.exit.code", comment: ""),
                    Int(exitStatus)
                )
                : text
            result = .failure(NSError(
                domain: "RunProcess",
                code: Int(exitStatus),
                userInfo: [NSLocalizedDescriptionKey: message]))
        }

        let completion = self.completion
        let onFinish = self.onFinish
        let token = self.token
        DispatchQueue.main.async { completion(result) }
        onFinish(token)
    }

    private static func normalize(_ data: Data) -> String {
        let raw = String(decoding: data, as: UTF8.self)
        return raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .newlines)
    }

    private func killProcessGroup() {
        let pid = task.processIdentifier
        if pid > 0 {
            kill(-pid, SIGTERM)
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.2) {
                kill(-pid, SIGKILL)
            }
        } else if task.isRunning {
            task.terminate()
        }
    }
}
