//
//  TerminalView.swift
//  RunProcess
//
//  交互式 PTY 终端视图：负责显示终端屏幕并把键盘输入转发给 PTY。
//

import SwiftUI
internal import AppKit

struct TerminalView: NSViewRepresentable {
    @ObservedObject var viewModel: CommandViewModel

    final class Coordinator {
        var didInitialFocus = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> TerminalScrollView {
        let scrollView = TerminalScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.borderType = .noBorder
        scrollView.contentView.drawsBackground = false

        let view = TerminalTextView(frame: NSRect(origin: .zero, size: scrollView.contentSize))
        view.configure()
        view.applyTheme(ThemeStore.shared.theme)
        scrollView.documentView = view
        return scrollView
    }

    func updateNSView(_ nsView: TerminalScrollView, context: Context) {
        guard let textView = nsView.documentView as? TerminalTextView else { return }
        textView.onKey = { [weak viewModel] data in
            viewModel?.sendTerminalInput(data)
        }
        textView.onKeyEvent = { [weak viewModel] event in
            viewModel?.encodeTerminalKey(event)
        }
        textView.onPaste = { [weak viewModel] text in
            viewModel?.pasteTerminalText(text)
        }
        textView.onResize = { [weak viewModel] cols, rows in
            // 布局阶段触发 resize，必须延后发布，避免在视图更新过程中修改 @Published。
            DispatchQueue.main.async {
                viewModel?.terminalResize(cols: cols, rows: rows)
            }
        }
        textView.onToggleInput = { [weak viewModel] in
            viewModel?.toggleTerminalInput()
        }
        textView.onAppearanceChange = { [weak viewModel] in
            DispatchQueue.main.async {
                viewModel?.refreshTerminalRendering()
            }
        }
        textView.applyTheme(ThemeStore.shared.theme)
        textView.setAttributed(viewModel.terminalAttributed)
        textView.setCursorCell(viewModel.terminalCursorPosition)

        viewModel.terminalFocusHandler = { [weak textView] in
            textView?.focusInWindow()
        }
        if viewModel.isTerminalActive, !context.coordinator.didInitialFocus {
            context.coordinator.didInitialFocus = true
            DispatchQueue.main.async { [weak textView] in
                textView?.focusInWindow()
            }
        }
    }
}

final class TerminalScrollView: NSScrollView {
    override func layout() {
        super.layout()
        guard let textView = documentView as? TerminalTextView else { return }
        let target = contentView.bounds.size
        if textView.frame.size != target {
            textView.frame = NSRect(origin: .zero, size: target)
        }
    }
}

final class TerminalTextView: NSTextView {
    var onKey: ((Data) -> Void)?
    var onKeyEvent: ((NSEvent) -> Data?)?
    var onPaste: ((String) -> Void)?
    var onResize: ((Int, Int) -> Void)?
    var onToggleInput: (() -> Void)?
    var onAppearanceChange: (() -> Void)?

    private var lastCols = 0
    private var lastRows = 0
    private var cursorCell: (row: Int, col: Int) = (0, 0)
    private var markedTextString = ""
    private var markedTextSelectedRange = NSRange(location: 0, length: 0)
    private var terminalFont = ThemeFonts.terminalFont(theme: ThemeStore.shared.theme)

    private static let specialKeyCodes: Set<UInt16> = [
        36, 76, 48, 51, 53, 114, 117,
        123, 124, 125, 126, 115, 119, 116, 121,
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111
    ]

    func configure() {
        isEditable = true
        isSelectable = false
        isRichText = true
        drawsBackground = false
        backgroundColor = .clear
        textContainerInset = NSSize(width: 8, height: 8)
        textContainer?.lineFragmentPadding = 0
        textContainer?.widthTracksTextView = true
        textContainer?.containerSize = NSSize(
            width: 0,
            height: CGFloat.greatestFiniteMagnitude
        )
        isHorizontallyResizable = false
        isVerticallyResizable = false
        autoresizingMask = []
        font = terminalFont
    }

    /// 主题变化时更新终端字体与内边距；字号变化后终端行列数也会随之重算。
    func applyTheme(_ theme: ThemeConfig) {
        let newFont = ThemeFonts.terminalFont(theme: theme)
        let inset: CGFloat = theme.metrics.isCompact ? 4 : 8
        var changed = false
        if newFont.fontName != terminalFont.fontName || abs(newFont.pointSize - terminalFont.pointSize) > 0.01 {
            terminalFont = newFont
            font = newFont
            changed = true
        }
        if textContainerInset.width != inset || textContainerInset.height != inset {
            textContainerInset = NSSize(width: inset, height: inset)
            changed = true
        }
        if changed {
            needsDisplay = true
            updateTerminalSize()
        }
    }

    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { false }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateTerminalSize()
    }

    override func layout() {
        super.layout()
        updateTerminalSize()
    }

    func focusInWindow() {
        guard let window else { return }
        if window.firstResponder !== self {
            window.makeFirstResponder(self)
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
    }

    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        // 终端光标由 TerminalEmulator 渲染，不让 NSTextView 额外绘制系统插入点。
    }

    func setCursorCell(_ position: (row: Int, col: Int)) {
        if cursorCell.row != position.row || cursorCell.col != position.col {
            cursorCell = position
            if hasMarkedText() {
                needsDisplay = true
                inputContext?.invalidateCharacterCoordinates()
            }
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        onAppearanceChange?()
        needsDisplay = true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command),
           event.charactersIgnoringModifiers?.lowercased() == "i" {
            onToggleInput?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if modifiers.contains(.command) {
            let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
            if key == "v" {
                if let text = NSPasteboard.general.string(forType: .string), !text.isEmpty {
                    onPaste?(text)
                }
                return
            }
            if key == "c" {
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(string, forType: .string)
                return
            }
            super.keyDown(with: event)
            return
        }
        if hasMarkedText() {
            interpretKeyEvents([event])
            return
        }
        if isTextInputEvent(event) {
            interpretKeyEvents([event])
            return
        }
        if let data = onKeyEvent?(event) ?? TerminalKeyEncoder.encode(event) {
            onKey?(data)
        } else {
            super.keyDown(with: event)
        }
    }

    private func isTextInputEvent(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if modifiers.contains(.control) || modifiers.contains(.option) || modifiers.contains(.command) {
            return false
        }
        if Self.specialKeyCodes.contains(event.keyCode) { return false }
        return true
    }

    // MARK: - IME / 多语言输入

    private static func stringValue(_ value: Any) -> String {
        if let string = value as? String { return string }
        if let attributed = value as? NSAttributedString { return attributed.string }
        return ""
    }

    override func insertText(_ string: Any, replacementRange: NSRange) {
        let text = Self.stringValue(string)
        clearMarkedText()
        guard !text.isEmpty else { return }
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\r")
            .replacingOccurrences(of: "\n", with: "\r")
        onKey?(Data(normalized.utf8))
    }

    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        markedTextString = Self.stringValue(string)
        markedTextSelectedRange = selectedRange
        needsDisplay = true
        if markedTextString.isEmpty {
            clearMarkedText()
        } else {
            inputContext?.invalidateCharacterCoordinates()
        }
    }

    override func unmarkText() {
        clearMarkedText()
    }

    override func hasMarkedText() -> Bool {
        !markedTextString.isEmpty
    }

    override func markedRange() -> NSRange {
        if hasMarkedText() {
            return NSRange(location: 0, length: markedTextString.utf16.count)
        }
        return NSRange(location: NSNotFound, length: 0)
    }

    override func selectedRange() -> NSRange {
        if hasMarkedText() { return markedTextSelectedRange }
        return NSRange(location: 0, length: 0)
    }

    override func attributedSubstring(forProposedRange range: NSRange,
                                      actualRange: NSRangePointer?) -> NSAttributedString? {
        actualRange?.pointee = NSRange(location: 0, length: 0)
        return nil
    }

    override func validAttributesForMarkedText() -> [NSAttributedString.Key] {
        [.underlineStyle, .foregroundColor, .backgroundColor]
    }

    override func firstRect(forCharacterRange range: NSRange,
                            actualRange: NSRangePointer?) -> NSRect {
        actualRange?.pointee = range
        guard let window else { return .zero }
        let rect = cellRect(row: cursorCell.row, col: cursorCell.col)
        return window.convertToScreen(convert(rect, to: nil))
    }

    override func characterIndex(for point: NSPoint) -> Int { 0 }

    override func doCommand(by selector: Selector) {
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            if hasMarkedText() {
                clearMarkedText()
            } else {
                onKey?(Data([0x1B]))
            }
            return
        }
        if selector == #selector(NSResponder.deleteBackward(_:)) {
            if hasMarkedText() {
                if !markedTextString.isEmpty {
                    markedTextString.removeLast()
                    markedTextSelectedRange = NSRange(location: 0, length: markedTextString.utf16.count)
                    needsDisplay = true
                    inputContext?.invalidateCharacterCoordinates()
                }
            } else {
                onKey?(Data([0x7F]))
            }
            return
        }
        if selector == #selector(NSResponder.insertNewline(_:)) && !hasMarkedText() {
            onKey?(Data([0x0D]))
        }
    }

    private func clearMarkedText() {
        guard !markedTextString.isEmpty else { return }
        markedTextString = ""
        markedTextSelectedRange = NSRange(location: 0, length: 0)
        needsDisplay = true
        inputContext?.invalidateCharacterCoordinates()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard !markedTextString.isEmpty else { return }
        let widthInCells = max(1, markedTextString.count)
        let rect = cellRect(row: cursorCell.row, col: cursorCell.col, widthInCells: widthInCells)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: terminalFont,
            .foregroundColor: NSColor.labelColor,
            .backgroundColor: NSColor.selectedTextBackgroundColor.withAlphaComponent(0.35),
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ]
        NSAttributedString(string: markedTextString, attributes: attributes)
            .draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    private func cellRect(row: Int, col: Int, widthInCells: Int = 1) -> NSRect {
        let inset = textContainerInset
        let charWidth = max(1, ("M" as NSString).size(withAttributes: [.font: terminalFont]).width)
        let lineHeight = max(1, ceil(terminalFont.ascender - terminalFont.descender + terminalFont.leading))
        let x = inset.width + CGFloat(col) * charWidth
        let yTop = inset.height + CGFloat(row) * lineHeight
        let y = isFlipped ? yTop : bounds.height - yTop - lineHeight
        return NSRect(x: x, y: y, width: charWidth * CGFloat(widthInCells), height: lineHeight)
    }

    func setAttributed(_ attributed: NSAttributedString) {
        guard let storage = textStorage else { return }
        if !storage.isEqual(to: attributed) {
            storage.setAttributedString(attributed)
            needsDisplay = true
        }
    }

    private func updateTerminalSize() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let inset = textContainerInset
        let width = max(1, bounds.width - inset.width * 2)
        let height = max(1, bounds.height - inset.height * 2)
        textContainer?.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        let charWidth = max(1, ("M" as NSString).size(withAttributes: [.font: terminalFont]).width)
        let lineHeight = max(1, ceil(terminalFont.ascender - terminalFont.descender + terminalFont.leading))
        let cols = max(20, Int(floor(width / charWidth)))
        let rows = max(5, Int(floor(height / lineHeight)))
        guard cols != lastCols || rows != lastRows else { return }
        lastCols = cols
        lastRows = rows
        onResize?(cols, rows)
    }
}

enum TerminalKeyEncoder {
    static func encode(_ event: NSEvent,
                       applicationCursorKeys: Bool = false) -> Data? {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let shift = modifiers.contains(.shift)
        let option = modifiers.contains(.option)
        let control = modifiers.contains(.control)
        let modifier = 1 + (shift ? 1 : 0) + (option ? 2 : 0) + (control ? 4 : 0)

        func csi(_ code: String) -> Data? {
            if modifier > 1 {
                return Data("\u{1B}[1;\(modifier)\(code)".utf8)
            }
            return Data("\u{1B}[\(code)".utf8)
        }
        func tilde(_ number: Int) -> Data? {
            if modifier > 1 {
                return Data("\u{1B}[\(number);\(modifier)~".utf8)
            }
            return Data("\u{1B}[\(number)~".utf8)
        }
        func ss3(_ final: String) -> Data? {
            if modifier > 1 {
                return Data("\u{1B}[1;\(modifier)\(final)".utf8)
            }
            return Data("\u{1B}O\(final)".utf8)
        }

        switch event.keyCode {
        case 36, 76: // Return / Enter
            return Data([0x0D])
        case 48: // Tab
            if shift { return Data("\u{1B}[Z".utf8) }
            return Data([0x09])
        case 51: // Delete (Backspace)
            if option { return Data([0x1B, 0x7F]) }
            if control { return Data([0x08]) }
            return Data([0x7F])
        case 53: // Escape
            if option { return Data([0x1B, 0x1B]) }
            return Data([0x1B])
        case 117: // Forward Delete
            return tilde(3)
        case 114: // Insert
            return tilde(2)
        case 123: // Left
            if modifier > 1 { return csi("D") }
            return Data((applicationCursorKeys ? "\u{1B}OD" : "\u{1B}[D").utf8)
        case 124: // Right
            if modifier > 1 { return csi("C") }
            return Data((applicationCursorKeys ? "\u{1B}OC" : "\u{1B}[C").utf8)
        case 125: // Down
            if modifier > 1 { return csi("B") }
            return Data((applicationCursorKeys ? "\u{1B}OB" : "\u{1B}[B").utf8)
        case 126: // Up
            if modifier > 1 { return csi("A") }
            return Data((applicationCursorKeys ? "\u{1B}OA" : "\u{1B}[A").utf8)
        case 115: // Home
            if modifier > 1 { return csi("H") }
            return Data((applicationCursorKeys ? "\u{1B}OH" : "\u{1B}[H").utf8)
        case 119: // End
            if modifier > 1 { return csi("F") }
            return Data((applicationCursorKeys ? "\u{1B}OF" : "\u{1B}[F").utf8)
        case 116: // Page Up
            return tilde(5)
        case 121: // Page Down
            return tilde(6)
        case 122: return ss3("P")
        case 120: return ss3("Q")
        case 99: return ss3("R")
        case 118: return ss3("S")
        case 96: return tilde(15)
        case 97: return tilde(17)
        case 98: return tilde(18)
        case 100: return tilde(19)
        case 101: return tilde(20)
        case 109: return tilde(21)
        case 103: return tilde(23)
        case 111: return tilde(24)
        default:
            break
        }

        if control {
            if let chars = event.charactersIgnoringModifiers?.lowercased(),
               chars.count == 1,
               let scalar = chars.unicodeScalars.first {
                let value = scalar.value
                if value >= 97 && value <= 122 { // a-z
                    return Data([UInt8(value - 96)])
                }
                switch chars {
                case "[": return Data([0x1B])
                case "\\": return Data([0x1C])
                case "]": return Data([0x1D])
                case "^": return Data([0x1E])
                case "_": return Data([0x1F])
                case "@": return Data([0x00])
                case " ": return Data([0x00])
                case "?": return Data([0x7F])
                default: break
                }
            }
            return nil
        }

        if option {
            let chars = event.charactersIgnoringModifiers ?? event.characters
            if let chars, !chars.isEmpty {
                return Data(("\u{1B}" + chars).utf8)
            }
        }
        if let chars = event.characters, !chars.isEmpty {
            return Data(chars.utf8)
        }
        return nil
    }

}
