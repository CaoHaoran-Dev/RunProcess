//
//  RunTextField.swift
//  RunProcess
//
//  Created by Haoran on 2026/8/21.
//

import SwiftUI
internal import AppKit

struct RunTextField: NSViewRepresentable {
    @Binding var text: String
    let onTab: () -> Void
    let onEnter: () -> Void
    let onOptionEnter: () -> Void
    let onUp: () -> String?
    let onDown: () -> String?
    var onCancel: (() -> Void)? = nil
    var onToggleInput: (() -> Void)? = nil
    /// 预览渲染时可传入指定主题；正常窗口为 nil，跟随当前主题。
    var theme: ThemeConfig? = nil

    var onCoordinatorReady: ((Coordinator) -> Void)? = nil

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = CustomTextView()
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.containerSize = NSSize(width: scrollView.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.autoresizingMask = [.width]

        textView.registerForDraggedTypes([NSPasteboard.PasteboardType("NSFilenamesPboardType")])

        scrollView.documentView = textView
        context.coordinator.textView = textView
        context.coordinator.scrollView = scrollView
        textView.string = text

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        applyTheme(theme ?? ThemeStore.shared.theme, to: textView, scrollView: scrollView)

        DispatchQueue.main.async {
            onCoordinatorReady?(context.coordinator)
        }

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let textView = nsView.documentView as? CustomTextView else { return }
        if textView.string != text { textView.string = text }
        textView.textContainer?.containerSize = NSSize(width: nsView.contentSize.width, height: .greatestFiniteMagnitude)
        textView.layoutManager?.ensureLayout(for: textView.textContainer!)
        applyTheme(theme ?? ThemeStore.shared.theme, to: textView, scrollView: nsView)
        let clipView = nsView.contentView
        let docHeight = textView.intrinsicContentSize.height
        let visibleHeight = clipView.bounds.height
        if docHeight > visibleHeight {
            clipView.scroll(to: NSPoint(x: 0, y: docHeight - visibleHeight))
        }
    }

    /// 把主题里的输入字体、颜色和行高应用到 NSTextView。
    private func applyTheme(_ theme: ThemeConfig, to textView: NSTextView, scrollView: NSScrollView) {
        let font = ThemeFonts.inputFont(theme: theme)
        let lineHeight = ThemeFonts.inputLineHeight(theme: theme)
        let color = theme.textColor(for: .input)

        let currentStyle = textView.defaultParagraphStyle
        if currentStyle?.minimumLineHeight != lineHeight || currentStyle?.maximumLineHeight != lineHeight {
            let style = (currentStyle?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
            style.minimumLineHeight = lineHeight
            style.maximumLineHeight = lineHeight
            textView.defaultParagraphStyle = style
            if let storage = textView.textStorage, storage.length > 0 {
                storage.addAttribute(.paragraphStyle, value: style,
                                     range: NSRange(location: 0, length: storage.length))
            }
        }
        if textView.font != font { textView.font = font }
        if textView.textColor != color { textView.textColor = color }
        textView.insertionPointColor = color
        if let style = textView.defaultParagraphStyle {
            textView.typingAttributes = [
                .font: font,
                .paragraphStyle: style,
                .foregroundColor: color
            ]
        }

        let inset = theme.metrics.inputVerticalPadding
        if scrollView.contentInsets.top != inset || scrollView.contentInsets.bottom != inset {
            scrollView.contentInsets = NSEdgeInsets(top: inset, left: 0, bottom: inset, right: 0)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: RunTextField
        weak var textView: CustomTextView?
        weak var scrollView: NSScrollView?

        init(_ parent: RunTextField) { self.parent = parent }

        func restoreFocus() {
            guard let textView = textView else { return }

            func attempt(retries: Int = 3) {
                guard let window = textView.window else { return }
                guard window.isKeyWindow, window.attachedSheet == nil else {
                    if retries > 0 {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            attempt(retries: retries - 1)
                        }
                    }
                    return
                }
                if window.firstResponder !== textView {
                    window.makeFirstResponder(textView)
                }
            }
            attempt()
        }

        // 👇 新增：强制成为第一响应者
        func forceFocus() {
            guard let textView = textView, let window = textView.window else { return }
            if window.firstResponder !== textView {
                window.makeFirstResponder(textView)
            }
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = textView else { return }
            parent.text = textView.string
            scrollView?.contentInsets = NSEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                parent.onCancel?()
                return true
            }

            if commandSelector == #selector(NSResponder.insertTab(_:)) {
                parent.onTab()
                return true
            }

            if commandSelector == #selector(NSResponder.insertBacktab(_:)) {
                insertSpaces(textView)
                return true
            }

            if commandSelector == #selector(NSResponder.moveUp(_:)) {
                let pos = textView.selectedRange.location
                let ns = textView.string as NSString
                let lineRange = ns.lineRange(for: NSRange(location: pos, length: 0))
                if pos == 0 || lineRange.location == 0 {
                    if let cmd = parent.onUp() {
                        textView.string = cmd
                        parent.text = cmd
                        textView.selectedRange = NSRange(location: cmd.count, length: 0)
                    }
                    return true
                }
                return false
            }

            if commandSelector == #selector(NSResponder.moveDown(_:)) {
                let pos = textView.selectedRange.location
                let ns = textView.string as NSString
                let lineRange = ns.lineRange(for: NSRange(location: pos, length: 0))
                if pos == ns.length || lineRange.location + lineRange.length == ns.length {
                    if let cmd = parent.onDown() {
                        textView.string = cmd
                        parent.text = cmd
                        textView.selectedRange = NSRange(location: cmd.count, length: 0)
                    }
                    return true
                }
                return false
            }
            return false
        }

        private func insertSpaces(_ textView: NSTextView) {
            let ns = textView.string as NSString
            let range = textView.selectedRange
            let newText = ns.replacingCharacters(in: range, with: "    ")
            textView.string = newText
            textView.selectedRange = NSRange(location: range.location + 4, length: 0)
            parent.text = newText
        }
    }
}

class CustomTextView: NSTextView {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command),
           event.charactersIgnoringModifiers?.lowercased() == "i" {
            (delegate as? RunTextField.Coordinator)?.parent.onToggleInput?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let isReturn = event.keyCode == 36 || event.keyCode == 76

        if isReturn {
            if flags.contains(.option) {
                (delegate as? RunTextField.Coordinator)?.parent.onOptionEnter()
                return
            } else if flags.contains(.shift) {
                self.insertNewline(nil)
                return
            } else if flags.contains(.command) {
                self.insertNewline(nil)
                return
            } else {
                (delegate as? RunTextField.Coordinator)?.parent.onEnter()
                return
            }
        }

        super.keyDown(with: event)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let type = NSPasteboard.PasteboardType("NSFilenamesPboardType")
        guard let paths = sender.draggingPasteboard.propertyList(forType: type) as? [String],
              !paths.isEmpty else { return false }

        let escaped = ShellQuoting.quoteAll(paths)

        let ns = self.string as NSString
        let range = self.selectedRange
        let newText = ns.replacingCharacters(in: range, with: escaped)
        self.string = newText
        self.selectedRange = NSRange(location: range.location + (escaped as NSString).length, length: 0)
        (delegate as? RunTextField.Coordinator)?.parent.text = newText
        return true
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }

    override var intrinsicContentSize: NSSize {
        guard let lm = layoutManager, let tc = textContainer else { return super.intrinsicContentSize }
        lm.ensureLayout(for: tc)
        let rect = lm.usedRect(for: tc)
        return NSSize(width: tc.containerSize.width, height: max(rect.height + 10, 40))
    }
}
