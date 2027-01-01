//
//  OutputRenderer.swift
//  RunProcess
//
//  把命令输出渲染为富文本：ANSI 颜色 + 执行提示的 SF Symbol。
//

import SwiftUI
internal import AppKit

/// 输出区提示的语义类型，决定提示前显示的 SF Symbol。
enum OutputStatus: Equatable {
    case normal
    case success
    case failure
    case cancelled
    case warning

    var traceName: String {
        switch self {
        case .normal: return "normal"
        case .success: return "success"
        case .failure: return "failure"
        case .cancelled: return "cancelled"
        case .warning: return "warning"
        }
    }
}

enum OutputTextRenderer {

    static func render(_ text: String,
                       status: OutputStatus,
                       explanation: String?,
                       theme: ThemeConfig) -> NSAttributedString {
        let inputLength = text.count
        let hasExplanation = !(explanation ?? "").isEmpty
        let startedAt = Date()
        guard !text.isEmpty else {
            DeveloperTraceLog.record(
                .outputRendering,
                "status=\(status.traceName) inputLength=0 explanation=false resultLength=0 elapsedMs=0")
            return NSAttributedString()
        }

        // 错误解释在 outputText 末尾以 "\n\n" 分隔；渲染时把提示图标放在解释前面。
        let explanationSuffix: String?
        if let explanation, !explanation.isEmpty {
            explanationSuffix = "\n\n" + explanation
        } else {
            explanationSuffix = nil
        }
        let body: String
        if let suffix = explanationSuffix, text.hasSuffix(suffix) {
            body = String(text.dropLast(suffix.count))
        } else {
            body = text
        }

        let font = ThemeFonts.outputFont(theme: theme)
        let baseAttributes = defaultAttributes(theme: theme)
        let result = NSMutableAttributedString(
            attributedString: ANSIParser.parse(body, theme: theme))

        insertTruncationSymbols(in: result, font: font, baseAttributes: baseAttributes)

        if let explanation, !explanation.isEmpty, explanationSuffix != nil {
            result.append(NSAttributedString(string: "\n\n", attributes: baseAttributes))
            result.append(symbol("lightbulb.fill", color: theme.accentNSColor, font: font))
            result.append(NSAttributedString(string: " ", attributes: baseAttributes))
            result.append(ANSIParser.parse(explanation, theme: theme))
        }

        if let symbolName = statusSymbol(for: status) {
            let prefix = NSMutableAttributedString()
            prefix.append(symbol(symbolName, color: statusColor(for: status), font: font))
            prefix.append(NSAttributedString(string: " ", attributes: baseAttributes))
            result.insert(prefix, at: 0)
        }

        let elapsedMs = Int(Date().timeIntervalSince(startedAt) * 1000)
        let trace = "status=\(status.traceName) inputLength=\(inputLength) " +
            "explanation=\(hasExplanation) resultLength=\(result.length) elapsedMs=\(elapsedMs)"
        DeveloperTraceLog.record(.outputRendering, trace)
        return result
    }

    // MARK: - 提示符号

    private static func statusSymbol(for status: OutputStatus) -> String? {
        switch status {
        case .normal:
            return nil
        case .success:
            return "checkmark.circle.fill"
        case .failure:
            return "xmark.octagon.fill"
        case .cancelled:
            return "stop.circle.fill"
        case .warning:
            return "exclamationmark.triangle.fill"
        }
    }

    private static func statusColor(for status: OutputStatus) -> NSColor {
        switch status {
        case .success:
            return .systemGreen
        case .failure:
            return .systemRed
        case .cancelled, .warning:
            return .systemOrange
        case .normal:
            return .secondaryLabelColor
        }
    }

    /// 输出过长时追加的提示文案前插入警告符号。
    private static func insertTruncationSymbols(in attributed: NSMutableAttributedString,
                                                font: NSFont,
                                                baseAttributes: [NSAttributedString.Key: Any]) {
        let warning = NSLocalizedString("output.truncated.warning", comment: "")
        guard !warning.isEmpty else { return }
        var searchRange = NSRange(location: 0, length: attributed.length)
        while searchRange.length > 0 {
            let range = (attributed.string as NSString).range(
                of: warning, options: [], range: searchRange)
            guard range.location != NSNotFound else { break }
            let marker = NSMutableAttributedString()
            marker.append(symbol("exclamationmark.triangle.fill", color: .systemOrange, font: font))
            marker.append(NSAttributedString(string: " ", attributes: baseAttributes))
            attributed.insert(marker, at: range.location)
            let next = range.location + marker.length + range.length
            searchRange = NSRange(location: next, length: attributed.length - next)
        }
    }

    private static func defaultAttributes(theme: ThemeConfig) -> [NSAttributedString.Key: Any] {
        [
            .font: ThemeFonts.outputFont(theme: theme),
            .foregroundColor: theme.textColor(for: .output)
        ]
    }

    private static func symbol(_ name: String, color: NSColor, font: NSFont) -> NSAttributedString {
        let pointSize = max(10, font.pointSize - 1)
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: name)?
            .withSymbolConfiguration(configuration) else {
            return NSAttributedString()
        }
        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = CGRect(
            x: 0,
            y: (font.capHeight - image.size.height) / 2,
            width: image.size.width,
            height: image.size.height
        )
        return NSAttributedString(attachment: attachment)
    }
}
