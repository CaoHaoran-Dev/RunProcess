//
//  CommandViewModel.swift
//  RunProcess
//
//  Created by Haoran on 2026/8/21.
//

import SwiftUI
import Combine
internal import AppKit

class CommandViewModel: ObservableObject {
    @Published var inputText: String = ""
    @Published var outputText: String = ""
    @Published var outputAttributed: NSAttributedString = NSAttributedString()
    /// 当前输出的语义类型，决定提示前显示的 SF Symbol。
    private var outputStatus: OutputStatus = .normal
    /// 附加在失败输出末尾的解释文案（不含分隔符和图标）。
    private var outputExplanation: String?
    @Published var isRunning: Bool = false
    @Published var canCancel: Bool = false
    @Published var suggestions: [Suggestion] = []
    @Published var selectedIndex: Int = 0
    @Published var showHistoryPanel: Bool = false

    @Published var pendingSudoRequest: Bool = false

    // 交互式 PTY 终端状态
    @Published var isTerminalActive: Bool = false
    @Published var terminalAttributed: NSAttributedString = NSAttributedString()
    let terminalEmulator = TerminalEmulator()
    var terminalInputHandler: ((Data) -> Void)?
    var terminalResizeHandler: ((Int, Int) -> Void)?
    var terminalFocusHandler: (() -> Void)?

    /// 当前窗口绑定的远程主机 ID。nil 代表本地。
    @Published var activeRemoteHostId: String? = nil

    var usesSessionMode: Bool = false
    weak var session: Session?

    /// (command, isWorkflow, useSudo, password, forcePTY, onOutput, completion)
    var executeHandler: ((String, Bool, Bool, String?, Bool, ((String) -> Void)?, @escaping (Result<String, Error>) -> Void) -> Void)?
    var cancelHandler: (() -> Void)?

    private var historyIndex: Int = -1
    private var historyCommands: [String] = []
    private var currentInputBackup: String = ""
    /// 当前执行批次；用于丢弃旧任务迟到的回调，避免覆盖新命令的输出。
    private var executionToken: UUID?
    /// 已被用户取消的批次；其回调不应覆盖「已取消」提示。
    private var cancelledExecutionToken: UUID?

    private let suggester = CommandSuggester()
    private let history = CommandHistory.shared
    private let suggestionPanel = SuggestionPanel()
    private var cancellables = Set<AnyCancellable>()
    private weak var textField: NSView?

    private weak var textFieldCoordinator: RunTextField.Coordinator?

    // MARK: - Init

    init() {
        $inputText
            .dropFirst()
            .sink { [weak self] _ in
                self?.closeSuggestions()
                self?.resetHistoryNavigation()
            }
            .store(in: &cancellables)

        $outputText
            .sink { [weak self] _ in
                self?.rebuildOutputAttributed()
            }
            .store(in: &cancellables)

        ThemeStore.shared.$theme
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.rebuildOutputAttributed()
                if self.isTerminalActive {
                    self.refreshTerminalRendering()
                }
            }
            .store(in: &cancellables)
    }

    private func rebuildOutputAttributed() {
        outputAttributed = OutputTextRenderer.render(
            outputText,
            status: outputStatus,
            explanation: outputExplanation,
            theme: ThemeStore.shared.theme
        )
    }

    // MARK: - TextField 注册

    func registerTextField(_ view: NSView) {
        textField = view
    }

    func registerTextFieldCoordinator(_ coordinator: RunTextField.Coordinator) {
        textFieldCoordinator = coordinator
    }

    func restoreInputFocus() {
        if isTerminalActive {
            terminalFocusHandler?()
            return
        }
        if let coordinator = textFieldCoordinator {
            coordinator.restoreFocus()
        } else if let tv = textField as? NSTextView, let win = tv.window {
            guard win.isKeyWindow, win.attachedSheet == nil else { return }
            win.makeFirstResponder(tv)
        }
    }

    func forceRestoreInputFocus() {
        if isTerminalActive {
            terminalFocusHandler?()
            return
        }
        guard let win = session?.window else { return }
        if let coordinator = textFieldCoordinator {
            coordinator.forceFocus()
        } else if let tv = textField as? NSTextView {
            win.makeKey()
            win.makeFirstResponder(tv)
        }
    }

    var positioningView: NSView? {
        textField
    }

    // MARK: - 窗口宽度

    func resizeWindow(to width: CGFloat) {
        session?.setContentWidth(width)
    }

    // MARK: - 补全

    func requestSuggestions() {
        guard !inputText.isEmpty else {
            closeSuggestions()
            return
        }

        suggester.suggest(for: inputText) { [weak self] results in
            guard let self = self else { return }
            if results.isEmpty {
                self.closeSuggestions()
            } else {
                self.suggestions = results
                self.selectedIndex = 0
                suggestionPanel.show(with: self)
            }
        }
    }

    func selectNext() {
        guard !suggestions.isEmpty else { return }
        selectedIndex = (selectedIndex + 1) % suggestions.count
        suggestionPanel.updateContent(self)
    }

    func selectPrevious() {
        guard !suggestions.isEmpty else { return }
        selectedIndex = (selectedIndex - 1 + suggestions.count) % suggestions.count
        suggestionPanel.updateContent(self)
    }

    func confirmSelection() {
        guard selectedIndex < suggestions.count else { return }
        applySuggestion(suggestions[selectedIndex])
    }

    func closeSuggestions() {
        suggestions = []
        selectedIndex = 0
        suggestionPanel.hide()
    }

    // MARK: - 历史导航

    func navigateHistoryUp() -> String? {
        if historyCommands.isEmpty {
            // 按 frecency 降序：最常用/最近的在 index 0。
            historyCommands = history.getAll()
                .sorted { $0.frecency > $1.frecency }
                .map { $0.command }
            currentInputBackup = inputText
        }
        guard !historyCommands.isEmpty else { return nil }

        if historyIndex == -1 {
            // 首次按 ↑ 取最常用（最近）的一条。
            historyIndex = 0
        } else if historyIndex < historyCommands.count - 1 {
            // 继续向上：越往上越冷门，符合 frecency 排序直觉。
            historyIndex += 1
        }
        return historyCommands[historyIndex]
    }

    func navigateHistoryDown() -> String? {
        guard !historyCommands.isEmpty else { return nil }

        if historyIndex > 0 {
            // 向下回退，逐渐回到更常用的命令。
            historyIndex -= 1
            return historyCommands[historyIndex]
        } else if historyIndex == 0 {
            // 已到最常用一条，再按 ↓ 还原用户原始输入。
            historyIndex = -1
            return currentInputBackup
        }
        return nil
    }

    func resetHistoryNavigation() {
        historyIndex = -1
        historyCommands = []
        currentInputBackup = ""
    }

    // MARK: - 执行

    func executeCommand(useSudo: Bool, password: String?, forcePTY: Bool = false,
                        completion: @escaping (String) -> Void) {
        guard !inputText.isEmpty else { return }

        let originalInput = inputText
        var processedCommand = CommandPreprocessor.process(inputText)
        let isRemote = activeRemoteHostId != nil
        var keepAliasDisplay = false

        // 本地专属的命令预处理（自定义路径、别名、工作流）不能套到远程命令上：
        // 远程要在被控端用**它自己的**别名/工作流展开。
        if !isRemote {
            processedCommand = CommandPreprocessor.resolveCustomPath(processedCommand)

            processedCommand = WorkflowStore.shared.expandWorkflow(in: processedCommand)
            let aliasResult = AliasStore.shared.expandAliasWithInfo(in: processedCommand)
            processedCommand = aliasResult.command
            keepAliasDisplay = aliasResult.alias?.keepAliasOnExecute == true
            if !keepAliasDisplay && processedCommand != inputText {
                inputText = processedCommand
            }
        }
        DeveloperTraceLog.record(
            .commandPreprocessing,
            "changed=\(processedCommand != originalInput) inputLength=\(originalInput.count) " +
                "outputLength=\(processedCommand.count) remote=\(isRemote)")
        let isWorkflow = false

        let usesPTY = AppSettings.ptyEnabled || forcePTY
        if !usesPTY && !processedCommand.contains("\n") && CommandPreprocessor.isInteractive(processedCommand) {
            isRunning = false
            canCancel = false
            outputStatus = .failure
            outputExplanation = nil
            outputText = NSLocalizedString("error.interactive.command", comment: "")
            completion(outputText)
            return
        }

        history.record(keepAliasDisplay ? inputText : processedCommand)
        resetHistoryNavigation()

        guard let handler = executeHandler else {
            isRunning = false
            canCancel = false
            outputStatus = .failure
            outputExplanation = nil
            outputText = NSLocalizedString("error.executor.unconfigured", comment: "")
            completion(outputText)
            return
        }

        let token = UUID()
        executionToken = token
        cancelledExecutionToken = nil
        isRunning = true
        canCancel = true
        outputStatus = .normal
        outputExplanation = nil
        outputText = ""

        let onOutput: (String) -> Void = { [weak self] chunk in
            guard let self else { return }
            if Thread.isMainThread {
                self.outputText += chunk
            } else {
                DispatchQueue.main.async { self.outputText += chunk }
            }
        }

        handler(processedCommand, isWorkflow, useSudo, password, forcePTY, onOutput) { [weak self] result in
            guard let self = self else { return }
            DispatchQueue.main.async {
                // 新命令已启动：旧批次的迟到回调不更新界面。
                guard self.executionToken == token else {
                    completion(self.outputText)
                    return
                }
                // 用户已取消：保留「已取消」提示，不让底层进程的失败结果覆盖它。
                if self.cancelledExecutionToken == token {
                    self.isRunning = false
                    self.canCancel = false
                    self.outputStatus = .cancelled
                    self.outputExplanation = nil
                    self.outputText = NSLocalizedString("output.cancelled", comment: "")
                    completion(self.outputText)
                    return
                }
                self.isRunning = false
                self.canCancel = false
                switch result {
                case .success(let text):
                    self.outputStatus = text.isEmpty ? .success : .normal
                    self.outputExplanation = nil
                    self.outputText = text.isEmpty
                        ? NSLocalizedString("output.success", comment: "")
                        : text
                case .failure(let error):
                    let rawError = error.localizedDescription

                    if ErrorClassifier.isTTYError(rawError) {
                        self.outputStatus = .failure
                        self.outputExplanation = nil
                        self.outputText = NSLocalizedString("error.interactive.command", comment: "")
                        completion(self.outputText)
                        return
                    }

                    let explanation = self.explainError(rawError)
                    self.outputStatus = .failure
                    self.outputExplanation = explanation.isEmpty ? nil : explanation
                    self.outputText = explanation.isEmpty
                        ? rawError
                        : "\(rawError)\n\n\(explanation)"
                }
                completion(self.outputText)
            }
        }
    }

    func executeLastCommand(useSudo: Bool, password: String?, completion: @escaping (String) -> Void) {
        let entries = history.getAll()
        guard let lastEntry = entries.sorted(by: { $0.lastUsed > $1.lastUsed }).first else {
            return
        }
        inputText = lastEntry.command
        restoreInputFocus()
        executeCommand(useSudo: useSudo, password: password, completion: completion)
    }

    // MARK: - 错误解释

    private func explainError(_ rawError: String) -> String {
        let kind = ErrorClassifier.classify(rawError)
        DeveloperTraceLog.record(
            .errorExplanation,
            "kind=\(kind?.traceName ?? "none") enabled=\(AppSettings.explainErrors)")
        guard AppSettings.explainErrors, let kind else { return "" }

        switch kind {
        case .commandNotFound(let name):
            return String(format: NSLocalizedString("error.explain.not.found", comment: ""), name)
        case .permissionDenied:
            return NSLocalizedString("error.explain.permission", comment: "")
        case .fileNotFound:
            return NSLocalizedString("error.explain.no.file", comment: "")
        case .sudoRequired:
            return NSLocalizedString("error.explain.sudo.required", comment: "")
        case .network:
            return NSLocalizedString("error.explain.network", comment: "")
        case .disk:
            return NSLocalizedString("error.explain.disk", comment: "")
        case .syntax:
            return NSLocalizedString("error.explain.syntax", comment: "")
        }
    }

    func cancelExecution() {
        guard isRunning else { return }
        cancelledExecutionToken = executionToken
        cancelHandler?()
        isRunning = false
        canCancel = false
        outputStatus = .cancelled
        outputExplanation = nil
        outputText = NSLocalizedString("output.cancelled", comment: "")
    }

    func clearHistory() {
        history.clearAll()
        resetHistoryNavigation()
        closeSuggestions()
    }

    func clearOutput() {
        outputStatus = .normal
        outputExplanation = nil
        outputText = ""
        outputAttributed = NSAttributedString()
    }

    func copyOutputToPasteboard() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(outputText, forType: .string)
        restoreInputFocus()
    }

    func showSessionResetNotice() {
        outputStatus = .warning
        outputExplanation = nil
        outputText = NSLocalizedString("session.reset.notice", comment: "")
    }

    // MARK: - 交互式 PTY 终端

    func beginInteractiveTerminal(onInput: @escaping (Data) -> Void,
                                  onResize: @escaping (Int, Int) -> Void) {
        terminalEmulator.reset()
        terminalAttributed = terminalEmulator.render()
        terminalInputHandler = onInput
        terminalResizeHandler = onResize
        terminalEmulator.responseHandler = { [weak self] data in
            self?.terminalInputHandler?(data)
        }
        isTerminalActive = true
    }

    func feedTerminal(_ data: Data) {
        guard isTerminalActive else { return }
        terminalEmulator.feed(data)
        terminalAttributed = terminalEmulator.render()
    }

    func sendTerminalInput(_ data: Data) {
        terminalInputHandler?(data)
    }

    func encodeTerminalKey(_ event: NSEvent) -> Data? {
        TerminalKeyEncoder.encode(
            event,
            applicationCursorKeys: terminalEmulator.applicationCursorKeys
        )
    }

    var terminalCursorPosition: (row: Int, col: Int) {
        terminalEmulator.cursorPosition
    }

    func pasteTerminalText(_ text: String) {
        guard isTerminalActive, !text.isEmpty else { return }
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\r")
            .replacingOccurrences(of: "\n", with: "\r")
        let payload: String
        if terminalEmulator.bracketedPasteEnabled {
            payload = "\u{1B}[200~" + normalized + "\u{1B}[201~"
        } else {
            payload = normalized
        }
        sendTerminalInput(Data(payload.utf8))
    }

    func terminalResize(cols: Int, rows: Int) {
        guard cols != terminalEmulator.cols || rows != terminalEmulator.rows else {
            terminalResizeHandler?(cols, rows)
            return
        }
        terminalEmulator.resize(cols: cols, rows: rows)
        terminalAttributed = terminalEmulator.render()
        terminalResizeHandler?(cols, rows)
    }

    func refreshTerminalRendering() {
        guard isTerminalActive else { return }
        terminalAttributed = terminalEmulator.render()
    }

    /// 在 PTY 终端输入和 RunProcess 命令输入之间切换焦点（⌘I）。
    func toggleTerminalInput() {
        guard isTerminalActive else { return }
        if let window = session?.window, window.firstResponder is TerminalTextView {
            focusCommandInputDirect()
        } else {
            terminalFocusHandler?()
        }
    }

    private func focusCommandInputDirect() {
        if let coordinator = textFieldCoordinator {
            coordinator.forceFocus()
        } else if let tv = textField as? NSTextView, let win = session?.window {
            win.makeKey()
            win.makeFirstResponder(tv)
        }
    }

    func endInteractiveTerminal() {
        isTerminalActive = false
        terminalInputHandler = nil
        terminalResizeHandler = nil
        terminalFocusHandler = nil
        terminalEmulator.responseHandler = nil
    }

    private func applySuggestion(_ suggestion: Suggestion) {
        let words = inputText.split(separator: " ", omittingEmptySubsequences: false)
        if words.count > 1 {
            let prefix = words.dropLast().joined(separator: " ")
            inputText = prefix + " " + suggestion.text
        } else {
            inputText = suggestion.text
        }
        closeSuggestions()
        resetHistoryNavigation()
        restoreInputFocus()
    }
}

// MARK: - 纯函数：错误分类

enum ErrorClassifier {
    enum Kind {
        case commandNotFound(String)
        case permissionDenied
        case fileNotFound
        case sudoRequired
        case network
        case disk
        case syntax

        var traceName: String {
            switch self {
            case .commandNotFound: return "command-not-found"
            case .permissionDenied: return "permission-denied"
            case .fileNotFound: return "file-not-found"
            case .sudoRequired: return "sudo-required"
            case .network: return "network"
            case .disk: return "disk"
            case .syntax: return "syntax"
            }
        }
    }

    static func isTTYError(_ text: String) -> Bool {
        let t = ANSIParser.stripANSI(text).lowercased()
        let needles = [
            "not a terminal",
            "requires a tty",
            "a terminal is required",
            "no tty present",
            "stdin is not a tty",
            "inappropriate ioctl",
            "can't be run in this context",
            "cannot be run in this context",
            "unable to open /dev/tty",
        ]
        return needles.contains { t.contains($0) }
    }

    static func classify(_ text: String) -> Kind? {
        let t = ANSIParser.stripANSI(text).lowercased()

        if t.contains("command not found")
            || t.contains("unknown command")
            || t.contains("not found in path")
            || (t.contains("not found") && (t.contains("command") || t.contains("(eval)")))
        {
            return .commandNotFound(extractCommandName(from: t))
        }

        if t.contains("permission denied")
            || t.contains("operation not permitted")
            || t.contains("access denied")
            || t.contains("not authorized")
            || t.contains("must be owner")
            || t.contains("eacces")
        {
            return .permissionDenied
        }

        if t.contains("must be run as root")
            || t.contains("requires root")
            || t.contains("try again as root")
            || t.contains("you need to be root")
            || t.contains("superuser")
            || t.contains("are you root")
            || t.contains("not permitted")
        {
            return .sudoRequired
        }

        if t.contains("no such file or directory")
            || t.contains("does not exist")
            || t.contains("cannot find")
            || t.contains("can't find")
            || t.contains("unable to find")
            || t.contains("no such file")
        {
            return .fileNotFound
        }

        if t.contains("could not resolve host")
            || t.contains("name or service not known")
            || t.contains("temporary failure in name resolution")
            || t.contains("connection refused")
            || t.contains("connection timed out")
            || t.contains("connection reset")
            || t.contains("network is unreachable")
            || t.contains("no route to host")
            || t.contains("could not connect")
            || t.contains("failed to connect")
        {
            return .network
        }

        if t.contains("no space left")
            || t.contains("disk full")
            || t.contains("read-only file system")
            || t.contains("quota exceeded")
            || t.contains("input/output error")
            || t.contains("structure needs cleaning")
        {
            return .disk
        }

        if t.contains("parse error")
            || t.contains("syntax error")
            || t.contains("bad substitution")
            || t.contains("unmatched")
            || t.contains("unexpected token")
            || t.contains("unexpected end of file")
            || t.contains("unexpected eof")
            || t.contains("command substitution")
            || t.contains("unbound variable")
        {
            return .syntax
        }

        return nil
    }

    private static func extractCommandName(from text: String) -> String {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        let target = lines.first {
            let l = $0.lowercased()
            return l.contains("command not found")
                || l.contains("unknown command")
                || l.contains("not found in path")
                || l.contains("not found")
        } ?? text

        let afterPatterns: [String] = [
            #"(?:command not found|not found|unknown command)\s*:\s*(\S+)"#,
        ]
        let beforePatterns: [String] = [
            #"(\S+)\s*:\s*(?:command not found|not found)"#,
        ]

        for pattern in afterPatterns + beforePatterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let match = regex.firstMatch(in: target, range: NSRange(target.startIndex..., in: target)),
                  match.numberOfRanges > 1,
                  let range = Range(match.range(at: 1), in: target) else { continue }

            let candidate = String(target[range])
                .trimmingCharacters(in: CharacterSet(charactersIn: ":\"'`"))
            if isLikelyCommandName(candidate) {
                return candidate
            }
        }

        let separators: [Character] = [":", " ", "\t", "`", "'", "\""]
        let tokens = target.split(whereSeparator: { separators.contains($0) })
            .map(String.init)
            .filter { !$0.isEmpty }

        let keywordIndex = tokens.firstIndex {
            let l = $0.lowercased()
            return l == "command" || l == "unknown" || l == "not" || l == "found" || l == "path"
        }

        if let idx = keywordIndex {
            let after = tokens[(idx + 1)...]
            if let candidate = after.first(where: { isLikelyCommandName($0) }) {
                return candidate
            }
            let before = tokens[..<idx]
            if let candidate = before.last(where: { isLikelyCommandName($0) }) {
                return candidate
            }
        }

        for token in tokens {
            if isLikelyCommandName(token) { return token }
        }
        return "unknown"
    }

    private static func isLikelyCommandName(_ token: String) -> Bool {
        guard !token.isEmpty else { return false }
        let excluded: Set<String> = [
            "zsh", "bash", "sh", "fish", "dash", "ksh", "csh", "tcsh",
            "command", "unknown", "not", "found", "path",
            "no", "such", "file", "or", "directory",
            "(eval)", "(command)", "(anon)", "eval", "command", "anon",
        ]
        if excluded.contains(token.lowercased()) { return false }
        if Int(token) != nil { return false }
        if token.allSatisfy({ !$0.isLetter && !$0.isNumber && $0 != "_" && $0 != "-" && $0 != "." }) {
            return false
        }
        return true
    }
}

// MARK: - 纯函数：命令预处理

enum CommandPreprocessor {
    static func process(_ input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        if lower.hasPrefix("open ") || lower.hasPrefix("start ") { return trimmed }

        let unwrapped = unwrapQuotes(trimmed)

        if unwrapped.hasSuffix(".app") || unwrapped.hasSuffix(".app/") {
            return "open \(ShellQuoting.quote(unwrapped))"
        }

        if let range = unwrapped.range(of: ".app", options: .backwards) {
            let appPath = String(unwrapped[..<range.upperBound])
            let afterApp = String(unwrapped[range.upperBound...])
            if afterApp.hasPrefix("/Contents/MacOS/") {
                let executable = String(afterApp.dropFirst("/Contents/MacOS/".count))
                // 只把「单个可执行文件名」视为主程序路径；CLI 工具可能位于
                // xxx.app/Contents/MacOS/helper 或 Resources/...，不能误当 App 打开。
                let components = executable.split(separator: "/", omittingEmptySubsequences: false)
                let isSingleComponent = components.count == 1 && !executable.isEmpty && !executable.contains(" ")
                if isSingleComponent {
                    let infoPlist = (appPath as NSString).appendingPathComponent("Contents/Info.plist")
                    if FileManager.default.fileExists(atPath: infoPlist) {
                        let dict = NSDictionary(contentsOfFile: infoPlist)
                        if let bundleExec = dict?["CFBundleExecutable"] as? String,
                           bundleExec != executable {
                            return trimmed
                        }
                    }
                    return "open \(ShellQuoting.quote(appPath))"
                }
            }
        }
        return trimmed
    }

    static func resolveCustomPath(_ command: String) -> String {
        let parts = command.split(separator: " ", maxSplits: 1,
                                  omittingEmptySubsequences: false)
        guard let first = parts.first, !first.isEmpty else { return command }
        let name = String(first)

        if name.contains("/") { return command }

        guard let appPath = PathStore.shared.findApp(named: name) else {
            return command
        }

        if parts.count == 1 {
            return "open \(ShellQuoting.quote(appPath))"
        } else {
            return "open -a \(ShellQuoting.quote(name)) \(parts[1])"
        }
    }

    static func isInteractive(_ command: String) -> Bool {
        let unquoted = stripQuotes(command)
        let hasPipe = unquoted.contains("|")
        let hasRedirect = unquoted.contains(">") || unquoted.contains("<")

        let firstPart = command.split(separator: "|").first.map(String.init) ?? command
        let trimmed = firstPart.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        let effectiveTokens = unwrappedCommandTokens(commandTokens(trimmed))
        guard let executableToken = effectiveTokens.first else { return false }
        let executable = (executableToken as NSString).lastPathComponent.lowercased()
        let arguments = Array(effectiveTokens.dropFirst())

        // 带远程命令参数的 ssh / sftp / scp 不算交互：
        //   ssh host 'uname -a' / ssh -p 22 user@host ls -la / sftp host:path
        if let remote = remoteCommandKind(effectiveTokens) {
            switch remote {
            case .nonInteractive:
                return false
            case .interactive:
                return !hasPipe && !hasRedirect
            }
        }

        if isGitInteractiveCommand(executable: executable, arguments: arguments) {
            if hasPipe || hasRedirect { return false }
            return true
        }
        if isInteractiveToolName(executable)
            || hasInteractiveFlags(executable: executable, arguments: arguments) {
            if hasPipe || hasRedirect { return false }
            return true
        }
        if isSubcommandInteractive(executable: executable, arguments: arguments) {
            if hasPipe || hasRedirect { return false }
            return true
        }
        return false
    }

    private static let interactiveToolNames: Set<String> = [
        // 编辑器
        "vim","vi","nvim","gvim","view","vimdiff","ex","nano","pico","joe","micro",
        "ne","neovim","emacs","emacsclient","helix","hx","kak","kakoune","mcedit",
        "ed","jed","mg","zile","tilde","dte","amp",
        // 分页器 / 阅读器
        "less","more","most","man","info","pinfo","moar","ov","lnav","bat","batcat",
        // 监控与系统工具
        "top","htop","btop","bpytop","bashtop","glances","iotop","iftop","nload",
        "nethogs","nmon","atop","dstat","powertop","nvtop","radeontop","btm","bottom",
        "ytop","zenith","bandwhich","s-tui","watch","nmtui","alsamixer","pulsemixer",
        "bluetoothctl","cfdisk","fdisk","gdisk","parted","crontab","passwd","chsh",
        "chfn","visudo","vipw","vigr","ssh-keygen","expect",
        // 终端复用器 / 文件管理器
        "tmux","screen","zellij","byobu","dvtm","abduco",
        "ranger","nnn","lf","mc","vifm","yazi","broot","felix","fzf","skim","sk",
        // 数据库客户端
        "mysql","mariadb","psql","pgcli","mycli","sqlite3","duckdb","redis-cli",
        "mongosh","mongo","cqlsh","clickhouse-client","influx","litecli","usql",
        "sqlplus","sqlcmd",
        // 调试器
        "gdb","lldb","lldb-mi","radare2","r2","rizin","rz","pwndbg","gef","peda",
        "dlv","delve","rust-gdb","rust-lldb",
        // 解释器 / REPL
        "python","python2","python3","ipython","pypy","pypy3","node","nodejs",
        "deno","bun","tsx","ts-node","irb","pry","ruby","perl","php","lua","luajit",
        "R","julia","ghci","runghc","guile","racket","scheme","sbcl","clisp",
        "ocaml","utop","erl","iex","elixir","scala","groovy","jshell","swift","lisp",
        // Shell
        "sh","bash","zsh","fish","dash","ksh","csh","tcsh","pwsh","powershell",
        "xonsh","nu","elvish","ion","yash",
        // 网络与授权
        "ssh","sftp","ftp","telnet","mosh","nc","ncat","netcat","socat","rlogin",
        "sudo","su","doas",
        // 其他常见全屏 / 交互式工具
        "mail","mutt","pine","tig","lazygit","lazydocker","k9s","cmus","ncmpcpp",
        "mocp","calcurse","w3m","lynx","links","elinks","browsh","cmatrix","cava"
    ]

    private static let versionedToolPrefixes: [String] = [
        "python","pypy","ruby","perl","php","lua","node","ghci","julia","racket",
        "guile","sbcl","clisp","ocaml","erl","iex","elixir","scala","groovy","deno","bun"
    ]

    private static func isInteractiveToolName(_ name: String) -> Bool {
        if interactiveToolNames.contains(name) { return true }
        for prefix in versionedToolPrefixes {
            guard name.hasPrefix(prefix) else { continue }
            let suffix = name.dropFirst(prefix.count)
            if suffix.isEmpty || suffix.allSatisfy({ $0.isNumber || $0 == "." || $0 == "-" }) {
                return true
            }
        }
        return false
    }

    private static func hasInteractiveFlags(executable: String, arguments: [String]) -> Bool {
        let lower = arguments.map { $0.lowercased() }
        if lower.contains("--interactive") || lower.contains("--tty") || lower.contains("--pty") {
            return true
        }
        if lower.contains("-it") || lower.contains("-ti") { return true }
        let promptTools: Set<String> = [
            "rm","cp","mv","ln","git","docker","podman","kubectl","crontab",
            "ssh-keygen","gh","gcloud","aws","az","firebase","heroku"
        ]
        return promptTools.contains(executable) && lower.contains("-i")
    }

    private static func isGitInteractiveCommand(executable: String, arguments: [String]) -> Bool {
        guard executable == "git" else { return false }
        var index = 0
        let optionsWithValue: Set<String> = [
            "-C","-c","--git-dir","--work-tree","--namespace","--exec-path","--super-prefix"
        ]
        while index < arguments.count && arguments[index].hasPrefix("-") {
            if optionsWithValue.contains(arguments[index]) {
                index += 2
            } else {
                index += 1
            }
        }
        guard index < arguments.count else { return false }
        let subcommand = arguments[index].lowercased()
        let rest = Array(arguments[(index + 1)...])
        let lowerRest = rest.map { $0.lowercased() }
        let hasMessageFlag = lowerRest.contains {
            $0 == "-m" || $0.hasPrefix("-m") || $0.hasPrefix("--message")
                || $0 == "-F" || $0.hasPrefix("-f") || $0.hasPrefix("--file")
                || $0 == "--no-edit" || $0 == "-C" || $0.hasPrefix("--reuse-message")
                || $0 == "-c" || $0.hasPrefix("--reedit-message")
        }

        switch subcommand {
        case "commit", "merge", "revert":
            if subcommand == "revert" {
                return !lowerRest.contains { $0 == "--no-edit" || $0 == "-n" }
            }
            return !hasMessageFlag && !lowerRest.contains { $0 == "--no-edit" }
        case "rebase":
            return lowerRest.contains { $0 == "-i" || $0.hasPrefix("--interactive") }
        case "add", "checkout", "restore", "reset", "stash":
            return lowerRest.contains {
                $0 == "-p" || $0.hasPrefix("--patch") || $0 == "-i" || $0.hasPrefix("--interactive")
            }
        case "difftool", "mergetool", "send-email":
            return true
        default:
            return false
        }
    }

    private static func isSubcommandInteractive(executable: String, arguments: [String]) -> Bool {
        let lower = arguments.map { $0.lowercased() }
        switch executable {
        case "kubectl":
            return lower.contains("edit") || (lower.contains("exec") && (lower.contains("-it") || lower.contains("-ti")))
        case "docker", "podman":
            return lower.contains("exec") && (lower.contains("-it") || lower.contains("-ti"))
        case "crontab":
            return lower.contains("-e")
        case "gcloud":
            return lower.contains("auth") && lower.contains("login")
        case "gh":
            return lower.contains("auth") && lower.contains("login")
        case "aws":
            return lower.contains("configure")
        default:
            return false
        }
    }

    /// 判断 ssh / sftp / scp 这类“远程执行工具”的调用是否带非交互命令。
    /// 返回 nil 表示不是远程执行工具，交回普通列表判断。
    private enum RemoteCommandKind {
        case interactive
        case nonInteractive
    }

    private static func remoteCommandKind(_ tokens: [String]) -> RemoteCommandKind? {
        guard let first = tokens.first else { return nil }
        let tool = executableName(from: first).lowercased()

        switch tool {
        case "ssh":
            // 解析 ssh 选项后，剩下 `[user@]host [command...]`
            let rest = tokens.dropFirst()
            var positional: [String] = []
            var i = rest.startIndex
            while i < rest.endIndex {
                let t = rest[i]
                if t.hasPrefix("-") {
                    // 带参数的选项（-p port / -i key / -o opt）跳过其值
                    if sshOptionsWithValue.contains(t) {
                        i = rest.index(after: i)
                        if i < rest.endIndex { i = rest.index(after: i) }
                    } else {
                        i = rest.index(after: i)
                    }
                    continue
                }
                positional.append(t)
                i = rest.index(after: i)
            }
            // positional[0] 是 host，之后任何 token 都说明带命令
            return positional.count >= 2 ? .nonInteractive : .interactive

        case "sftp", "scp":
            // 带 src/dst 参数即非交互（scp host:file . / sftp host:path）
            return tokens.count >= 3 ? .nonInteractive : .interactive

        default:
            return nil
        }
    }

    private static let wrapperCommands: Set<String> = [
        "env","command","exec","builtin","nohup","time","nice","ionice","stdbuf","caffeinate"
    ]

    private static func isEnvAssignment(_ token: String) -> Bool {
        guard let eq = token.firstIndex(of: "="), eq != token.startIndex else { return false }
        let name = token[..<eq]
        return name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
            && name.first?.isNumber == false
    }

    private static func unwrappedCommandTokens(_ input: [String]) -> [String] {
        let tokens = input
        var index = 0
        while index < tokens.count {
            let token = tokens[index]
            if isEnvAssignment(token) {
                index += 1
                continue
            }
            let name = (token as NSString).lastPathComponent.lowercased()
            guard wrapperCommands.contains(name) else { break }
            index += 1

            switch name {
            case "command":
                if index < tokens.count, tokens[index] == "-v" || tokens[index] == "-V" {
                    return Array(tokens[index...])
                }
            case "env":
                while index < tokens.count, tokens[index].hasPrefix("-") {
                    let opt = tokens[index]
                    index += 1
                    if ["-u","--unset","-C","--chdir","-S","--split-string"].contains(opt),
                       index < tokens.count {
                        index += 1
                    }
                }
            case "nice":
                while index < tokens.count, tokens[index].hasPrefix("-") {
                    let opt = tokens[index]
                    index += 1
                    if ["-n","--adjustment"].contains(opt), index < tokens.count { index += 1 }
                }
            case "ionice":
                while index < tokens.count, tokens[index].hasPrefix("-") {
                    let opt = tokens[index]
                    index += 1
                    if ["-c","-n","-p","-P","-u","--class","--classdata"].contains(opt),
                       index < tokens.count {
                        index += 1
                    }
                }
            case "exec":
                while index < tokens.count, tokens[index].hasPrefix("-") {
                    let opt = tokens[index]
                    index += 1
                    if opt == "-a", index < tokens.count { index += 1 }
                }
            case "stdbuf":
                while index < tokens.count, tokens[index].hasPrefix("-") {
                    let opt = tokens[index]
                    index += 1
                    if ["-i","-o","-e"].contains(opt), index < tokens.count { index += 1 }
                }
            case "caffeinate":
                while index < tokens.count, tokens[index].hasPrefix("-") {
                    let opt = tokens[index]
                    index += 1
                    if opt == "-t", index < tokens.count { index += 1 }
                }
            case "time":
                while index < tokens.count, tokens[index].hasPrefix("-") { index += 1 }
            default:
                while index < tokens.count, tokens[index].hasPrefix("-") { index += 1 }
            }
        }
        return Array(tokens[index...])
    }

    /// 引号感知的命令 token 化，用于识别绝对路径、包装命令和参数。
    static func commandTokens(_ command: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var quote: Character?
        var escaped = false
        var hasToken = false

        for ch in command {
            if escaped {
                current.append(ch)
                escaped = false
                hasToken = true
                continue
            }
            if ch == "\\" && quote != "'" {
                escaped = true
                hasToken = true
                continue
            }
            if let q = quote {
                if ch == q {
                    quote = nil
                } else {
                    current.append(ch)
                }
                hasToken = true
                continue
            }
            if ch == "\"" || ch == "'" {
                quote = ch
                hasToken = true
                continue
            }
            if ch.isWhitespace {
                if hasToken {
                    tokens.append(current)
                    current = ""
                    hasToken = false
                }
                continue
            }
            current.append(ch)
            hasToken = true
        }
        if hasToken {
            tokens.append(current)
        }
        return tokens
    }

    /// 提取命令的第一个可执行 token（支持引号包裹含空格的绝对路径）。
    static func firstCommandToken(_ command: String) -> String {
        commandTokens(command).first ?? ""
    }

    /// 绝对/相对路径命令取最后一段作为可执行名。
    static func executableName(from command: String) -> String {
        let token = firstCommandToken(command)
        guard !token.isEmpty else { return "" }
        return (token as NSString).lastPathComponent
    }

    private static let sshOptionsWithValue: Set<String> = [
        "-b", "-c", "-D", "-E", "-e", "-F", "-I", "-i", "-J",
        "-L", "-l", "-m", "-O", "-o", "-p", "-Q", "-R", "-S",
        "-W", "-w"
    ]

    private static func unwrapQuotes(_ s: String) -> String {
        guard s.count >= 2 else { return s }
        let first = s.first!
        let last = s.last!
        if (first == "\"" && last == "\"") || (first == "'" && last == "'") {
            let inner = String(s.dropFirst().dropLast())
            if !inner.contains(first) {
                return inner
            }
        }
        return s
    }

    private static func stripQuotes(_ s: String) -> String {
        var result = ""
        var inSingle = false
        var inDouble = false
        var escaped = false
        for ch in s {
            if escaped { escaped = false; continue }
            if ch == "\\" { escaped = true; continue }
            if ch == "'" && !inDouble { inSingle.toggle(); continue }
            if ch == "\"" && !inSingle { inDouble.toggle(); continue }
            if !inSingle && !inDouble { result.append(ch) }
        }
        return result
    }
}
