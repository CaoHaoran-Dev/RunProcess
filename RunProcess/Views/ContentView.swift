//
//  ContentView.swift
//  RunProcess
//
//  Created by Haoran on 2026/8/19.
//

import SwiftUI
internal import AppKit

struct ContentView: View {
    @ObservedObject var viewModel: CommandViewModel
    @Environment(\.openWindow) private var openWindow
    @FocusState private var isFocused: Bool

    @State private var useSudo: Bool = AppSettings.defaultSudo
    @State private var showSudoPasswordDialog = false
    @State private var sudoPassword = ""
    @State private var outputHeight: CGFloat = 100

    @AppStorage(AppSettings.Keys.appearanceStyle) private var appearanceStyleRaw: String = AppSettings.appearanceStyleRaw.rawValue
    @AppStorage(AppSettings.Keys.defaultSudo) private var defaultSudo: Bool = false
    @AppStorage(AppSettings.Keys.mainUIMode) private var uiModeRaw: String = AppSettings.mainUIMode.rawValue

    private var appearanceStyle: AppearanceStyle { AppSettings.resolvedAppearanceStyle }

    private var uiMode: MainUIMode {
        MainUIMode(rawValue: uiModeRaw) ?? .classic
    }

    private let cornerRadius: CGFloat = 12

    init(viewModel: CommandViewModel) { self.viewModel = viewModel }

    var body: some View {
        Group {
            if viewModel.isTerminalActive {
                terminalLayout
            } else if uiMode == .classic {
                classicLayout
            } else {
                liteLayout
            }
        }
        .frame(height: contentHeight)
        .background(
            uiMode == .classic
                ? AnyView(AdaptiveWindowBackground(style: appearanceStyle).ignoresSafeArea())
                : AnyView(Color.clear)
        )
        .onExitCommand {
            if viewModel.isRunning {
                viewModel.cancelExecution()
            } else {
                viewModel.closeSuggestions()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("FocusTextField"))) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { isFocused = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .runProcessOpenWindow)) { note in
            guard let id = note.object as? String else { return }
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: id)
        }
        .sheet(isPresented: $showSudoPasswordDialog) {
            SudoPasswordDialog(
                password: $sudoPassword,
                onConfirm: { executeWithSudo() },
                onCancel: { showSudoPasswordDialog = false; sudoPassword = "" }
            )
        }
        .sheet(isPresented: $viewModel.showHistoryPanel) {
            HistorySearchView(viewModel: viewModel)
        }
        .onChange(of: showSudoPasswordDialog) { isShowing in
            if !isShowing { restoreInputFocus() }
        }
        .onChange(of: viewModel.showHistoryPanel) { isShowing in
            if !isShowing { restoreInputFocus() }
        }
        // 👈 快捷指令预设的 sudo 状态：消费后复位
        .onChange(of: viewModel.pendingSudoRequest) { pending in
            guard pending else { return }
            useSudo = true
            viewModel.pendingSudoRequest = false
        }
        // 👈 「默认以 root 执行」开关变化时，同步已开窗口的 useSudo，
        //    避免 Toggle 显示锁定但实际不 sudo（或反之）。
        .onChange(of: defaultSudo) { newValue in
            useSudo = newValue
        }
        // 👇 修复 Sheet 关闭后无法输入
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEndSheetNotification)) { _ in
            restoreInputFocus()
        }
        .onChange(of: contentHeight) { newHeight in
            viewModel.session?.setContentHeight(newHeight)
        }
        .onChange(of: viewModel.isTerminalActive) { active in
            if active {
                DispatchQueue.main.async { isFocused = false }
            } else {
                restoreInputFocus()
            }
        }
        // 👇 新增：监听菜单栏切换远程主机的广播
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("RemoteHostDidChange"))) { notification in
            if let hostId = notification.userInfo?["hostId"] as? String? {
                viewModel.activeRemoteHostId = hostId
                viewModel.session?.updateWindowTitle()
            }
        }
        // 👇 新增：动态切换 Classic / Lite 窗口样式
        .onChange(of: uiMode) { _ in
            viewModel.session?.updateUIMode()
        }
    }

    private func restoreInputFocus() {
        // 先尝试常规 SwiftUI 聚焦
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            isFocused = true
            // 再调用暴力夺回焦点，应对底层 NSWindow 失效
            viewModel.forceRestoreInputFocus()
        }
    }

    private var contentHeight: CGFloat {
        if viewModel.isTerminalActive {
            return 480
        } else if uiMode == .classic {
            return viewModel.outputText.isEmpty ? 140 : 120 + outputHeight
        } else {
            return viewModel.outputText.isEmpty
                ? 56
                : 56 + outputHeight + 24
        }
    }

    // MARK: - Interactive PTY
    private var terminalLayout: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "terminal")
                    .foregroundColor(.secondary)
                    .font(.system(size: 18))
                    .frame(width: 24, height: 44)

                inputField.frame(maxWidth: .infinity)

                if viewModel.isRunning && viewModel.canCancel {
                    Button(action: viewModel.cancelExecution) {
                        Image(systemName: "stop.circle.fill")
                            .foregroundColor(.red)
                            .font(.system(size: 22))
                    }
                    .buttonStyle(.plain)
                    .frame(width: 24, height: 44)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                uiMode == .lite
                    ? AnyView(AdaptiveGlassBackground(
                        style: appearanceStyle,
                        material: .headerView,
                        blendingMode: .withinWindow,
                        cornerRadius: 10))
                    : AnyView(RoundedRectangle(cornerRadius: 10)
                        .fill(Color(NSColor.controlBackgroundColor).opacity(0.6))
                        .shadow(color: .black.opacity(0.08), radius: 4, x: 0, y: 2))
            )

            HStack(spacing: 8) {
                Text(NSLocalizedString("terminal.input.hint", comment: ""))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
                Button(NSLocalizedString("terminal.toggle.input", comment: "")) {
                    viewModel.toggleTerminalInput()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundColor(.accentColor)
            }
            .padding(.horizontal, 4)

            TerminalView(viewModel: viewModel)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .background(Color.clear)
        }
        .padding(12)
        .background(
            uiMode == .lite
                ? AnyView(liteGlassBackground)
                : AnyView(Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(Color.primary.opacity(uiMode == .lite ? 0.08 : 0), lineWidth: 0.5)
        )
    }

    // MARK: - Classic
    private var classicLayout: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "terminal")
                    .foregroundColor(.secondary)
                    .font(.system(size: 18))
                    .frame(width: 24, height: 44)

                inputField.frame(maxWidth: .infinity)

                if viewModel.isRunning && viewModel.canCancel {
                    Button(action: viewModel.cancelExecution) {
                        Image(systemName: "stop.circle.fill")
                            .foregroundColor(.red)
                            .font(.system(size: 22))
                    }
                    .buttonStyle(.plain)
                    .frame(width: 24, height: 44)
                }

                Button {
                    executeCommand()
                } label: {
                    Image(systemName: viewModel.isRunning ? "ellipsis.circle" : "return")
                        .foregroundColor(.secondary)
                        .font(.system(size: 20))
                }
                .buttonStyle(.plain)
                .frame(width: 24, height: 44)
                .keyboardShortcut(.defaultAction)
                .disabled(viewModel.inputText.isEmpty || viewModel.isRunning)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(NSColor.controlBackgroundColor).opacity(0.6))
                    .shadow(color: .black.opacity(0.08), radius: 4, x: 0, y: 2)
            )

            optionsRow
            outputRow
        }
        .padding(20)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Lite
    private var liteLayout: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Image(systemName: "terminal.fill")
                    .foregroundColor(.secondary.opacity(0.4))
                    .font(.system(size: 16))
                    .frame(width: 44, height: 44)
                    .help(NSLocalizedString("hint.option.enter.sudo", comment: ""))
                
                inputField.frame(maxWidth: .infinity)

                if viewModel.isRunning {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 44, height: 44)
                } else {
                    if !viewModel.outputText.isEmpty {
                        // Lite 复制按钮
                        Button(action: viewModel.copyOutputToPasteboard) {
                            Image(systemName: "doc.on.doc")
                                .foregroundColor(.secondary.opacity(0.5))
                                .font(.system(size: 14))
                        }
                        .buttonStyle(.plain)
                        .help(NSLocalizedString("button.copy.output", comment: ""))
                        .padding(.trailing, 8)
                    }
                    
                    Button {
                        executeCommand()
                    } label: {
                        Image(systemName: "return")
                            .foregroundColor(.secondary.opacity(0.3))
                            .font(.system(size: 16))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.defaultAction)
                    .disabled(viewModel.inputText.isEmpty || viewModel.isRunning)
                    .frame(width: 44, height: 44)
                }
            }
            .frame(height: 56)
            .padding(.horizontal, 8)

            if !viewModel.outputText.isEmpty {
                Divider().opacity(0.5)
                outputRow
                    .padding(.vertical, 12)
                    .padding(.horizontal, 20)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity)
        .background(liteGlassBackground)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
    }

    @ViewBuilder
    private var liteGlassBackground: some View {
        switch appearanceStyle {
        case .none:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color(NSColor.windowBackgroundColor))
        case .frostedGlass:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(.ultraThinMaterial)
        case .liquidGlass:
            #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                Color.clear
                    .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
            }
            #else
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(.ultraThinMaterial)
            #endif
        }
    }

    // MARK: - 组件
    private var inputField: some View {
        RunTextField(
            text: $viewModel.inputText,
            onTab: viewModel.requestSuggestions,
            onEnter: { executeCommand() },
            onOptionEnter: executeWithSudoDirectly,
            onUp: { viewModel.navigateHistoryUp() },
            onDown: { viewModel.navigateHistoryDown() },
            onToggleInput: { handleCommandI() },
            onCoordinatorReady: { coordinator in
                viewModel.registerTextFieldCoordinator(coordinator)
            }
        )
        .focused($isFocused)
        .onAppear {
            if !viewModel.isTerminalActive { isFocused = true }
        }
        .frame(height: 44)
        .overlay(
            NSViewAccessor { nsView in viewModel.registerTextField(nsView) }
        )
    }

    private var optionsRow: some View {
        HStack {
            Toggle(isOn: Binding(
                get: { defaultSudo || useSudo },
                set: { useSudo = $0 }
            )) {
                HStack(spacing: 4) {
                    Image(systemName: defaultSudo ? "lock.fill" : "lock.shield")
                        .font(.system(size: 12))
                        .foregroundColor((defaultSudo || useSudo) ? .orange : .secondary)
                    Text(NSLocalizedString("sudo.toggle.label", comment: ""))
                        .font(.system(size: 12))
                        .foregroundColor((defaultSudo || useSudo) ? .orange : .secondary)
                }
            }
            .toggleStyle(.checkbox)
            .disabled(defaultSudo)
            
            Spacer()

            if !viewModel.outputText.isEmpty {
                Button(action: viewModel.clearOutput) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary.opacity(0.5))
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.copyOutputToPasteboard()
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary.opacity(0.7))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var outputRow: some View {
        if !viewModel.outputText.isEmpty {
            OutputTextView(
                attributed: viewModel.outputAttributed,
                height: outputHeight,
                onContentWidth: { width in
                    let target = min(max(width + 40, 520), 1200)
                    viewModel.resizeWindow(to: target)
                }
            )
            .frame(height: outputHeight)
            .background(
                OutputHeightMeasurer(
                    outputText: viewModel.outputText,
                    outputHeight: $outputHeight
                )
            )
            .transition(.opacity)
        } else {
            if uiMode == .classic {
                HStack(spacing: 16) {
                    Text(NSLocalizedString("hint.drag.file", comment: ""))
                    Text("·")
                    Text(NSLocalizedString("hint.tab.completion", comment: ""))
                    Text("·")
                    Text(NSLocalizedString("hint.history.navigation", comment: ""))
                    Text("·")
                    Text(NSLocalizedString("hint.hide.window", comment: ""))
                    Text("·")
                    Text(NSLocalizedString("hint.shift.enter", comment: ""))
                }
                .font(.system(size: 11))
                .foregroundColor(.secondary.opacity(0.6))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            }
        }
    }

    // MARK: - 逻辑
    func executeCommand(forcePTY: Bool = false) {
        guard !viewModel.inputText.isEmpty else { return }
        // 远程 root 由被控端弹出管理员授权，不需要在本机输入密码。
        if useSudo && viewModel.activeRemoteHostId == nil && !forcePTY {
            showSudoPasswordDialog = true
            sudoPassword = ""
        } else {
            viewModel.executeCommand(useSudo: useSudo, password: nil, forcePTY: forcePTY) { _ in
                viewModel.closeSuggestions()
            }
        }
    }

    /// 终端激活时切换 PTY / RunProcess 输入；否则强制用 PTY 执行当前命令。
    func handleCommandI() {
        if viewModel.isTerminalActive {
            viewModel.toggleTerminalInput()
        } else if !viewModel.inputText.isEmpty {
            executeCommand(forcePTY: true)
        }
    }

    func executeLastCommand() {
        guard !viewModel.isRunning else { return }
        if useSudo && viewModel.activeRemoteHostId == nil {
            let entries = CommandHistory.shared.getAll()
            if let last = entries.sorted(by: { $0.lastUsed > $1.lastUsed }).first {
                viewModel.inputText = last.command
                showSudoPasswordDialog = true
                sudoPassword = ""
            }
        } else {
            viewModel.executeLastCommand(useSudo: useSudo, password: nil) { _ in
                viewModel.closeSuggestions()
            }
        }
    }

    func executeWithSudoDirectly() {
        guard !viewModel.inputText.isEmpty else { return }
        showSudoPasswordDialog = true
        sudoPassword = ""
    }

    func executeWithSudo() {
        showSudoPasswordDialog = false
        let password = sudoPassword
        sudoPassword = ""
        viewModel.executeCommand(useSudo: true, password: password) { _ in
            viewModel.closeSuggestions()
        }
    }
}

// MARK: - 底部辅助 View

private struct OutputHeightMeasurer: View {
    let outputText: String
    @Binding var outputHeight: CGFloat

    var body: some View {
        GeometryReader { _ in
            Color.clear
                .onChange(of: outputText) { _ in updateHeight() }
                .onAppear { updateHeight() }
        }
    }

    private func updateHeight() {
        let lines = outputText.components(separatedBy: "\n").count
        let newHeight = min(max(CGFloat(lines) * 20 + 20, 60), 220)
        withAnimation(.easeInOut(duration: 0.15)) {
            outputHeight = newHeight
        }
    }
}

struct SudoPasswordDialog: View {
    @Binding var password: String
    let onConfirm: () -> Void
    let onCancel: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Image(systemName: "lock.shield.fill")
                    .foregroundColor(.orange)
                    .font(.system(size: 18))
                Text(NSLocalizedString("sudo.dialog.title", comment: ""))
                    .font(.headline)
                Spacer()
            }
            .padding(.horizontal, 4)

            Text(NSLocalizedString("sudo.dialog.message", comment: ""))
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            SecureField(NSLocalizedString("sudo.dialog.password.placeholder", comment: ""), text: $password)
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .onAppear { isFocused = true }
                .onSubmit { if !password.isEmpty { onConfirm() } }

            HStack(spacing: 12) {
                Spacer()
                Button(NSLocalizedString("button.cancel", comment: "")) { onCancel() }
                    .keyboardShortcut(.escape)
                Button(NSLocalizedString("button.execute", comment: "")) {
                    if !password.isEmpty { onConfirm() }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(password.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.ultraThinMaterial)
        )
    }
}

struct NSViewAccessor: NSViewRepresentable {
    let callback: (NSView) -> Void
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { callback(view) }
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
