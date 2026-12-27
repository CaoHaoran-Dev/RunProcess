//
//  ANSIParser.swift
//  RunProcess
//
//  Created by Haoran on 2026/10/3.
//

import SwiftUI
internal import AppKit

/// ANSI 解析器
///
/// 支持：
/// - 前景 / 背景色（标准 8 色 + 亮色 + 256 色 + 24-bit 真彩色）
/// - 粗体、斜体、下划线、反显、暗淡
/// - 各属性的单独重置（SGR 22/23/24/27/39/49）
enum ANSIParser {

    // MARK: - Public

    static func parse(_ input: String, theme: ThemeConfig = ThemeStore.shared.theme) -> NSAttributedString {
        if !theme.ansi.enabled {
            return plain(stripANSI(input), theme: theme)
        }
        let scheme: ColorScheme = ThemeSystemAppearance.scheme(for: theme.ansi.scheme)
        let palette = scheme == .dark ? theme.ansi.dark : theme.ansi.light

        let result = NSMutableAttributedString()
        var state = SGRState()

        // 把同状态的连续字符攒起来，减少 NSTextStorage 的属性片段数量
        var buffer = ""
        var bufferState = state

        func flush() {
            guard !buffer.isEmpty else { return }
            result.append(styledPiece(buffer, state: bufferState, theme: theme, scheme: scheme, palette: palette))
            buffer = ""
        }

        var i = input.startIndex
        while i < input.endIndex {
            let ch = input[i]

            if ch == "\u{1B}" {
                let next = input.index(after: i)
                if next < input.endIndex, input[next] == "[" {
                    var j = input.index(after: next)
                    var params = ""
                    var foundTerminator = false
                    while j < input.endIndex {
                        let c = input[j]
                        if c == "m" {
                            foundTerminator = true
                            break
                        }
                        if c.isNumber || c == ";" {
                            params.append(c)
                            j = input.index(after: j)
                        } else {
                            break
                        }
                    }
                    if foundTerminator {
                        flush()
                        applySGR(params, to: &state)
                        bufferState = state
                        i = input.index(after: j)
                        continue
                    }
                }
                i = input.index(after: i)
                continue
            }

            if buffer.isEmpty {
                bufferState = state
            }
            buffer.append(ch)
            i = input.index(after: i)
        }
        flush()

        return result
    }

    static func stripANSI(_ input: String) -> String {
        var result = ""
        var i = input.startIndex
        while i < input.endIndex {
            if input[i] == "\u{1B}" {
                let next = input.index(after: i)
                if next < input.endIndex, input[next] == "[" {
                    var j = input.index(after: next)
                    var found = false
                    while j < input.endIndex {
                        let c = input[j]
                        if c == "m" {
                            found = true
                            break
                        }
                        if c.isNumber || c == ";" {
                            j = input.index(after: j)
                        } else {
                            break
                        }
                    }
                    if found {
                        i = input.index(after: j)
                        continue
                    }
                }
                i = input.index(after: i)
                continue
            }
            result.append(input[i])
            i = input.index(after: i)
        }
        return result
    }

    // MARK: - 纯文本

    private static func plain(_ text: String, theme: ThemeConfig) -> NSAttributedString {
        let defaultColor = ThemeHexColor.nsColor(theme.text.output.color) ?? NSColor.labelColor
        let attrs: [NSAttributedString.Key: Any] = [
            .font: ThemeFonts.outputFont(theme: theme),
            .foregroundColor: defaultColor
        ]
        return NSAttributedString(string: text, attributes: attrs)
    }

    // MARK: - 单段属性

    private static func styledPiece(_ text: String,
                                    state: SGRState,
                                    theme: ThemeConfig,
                                    scheme: ColorScheme,
                                    palette: ANSIPalette) -> NSAttributedString {
        let defaultForeground = ThemeHexColor.nsColor(theme.text.output.color) ?? NSColor.labelColor
        let defaultBackground = NSColor.textBackgroundColor

        let effectiveFg: ANSIColor?
        let effectiveBg: ANSIColor?
        if state.reversed {
            effectiveFg = state.background ?? .defaultBackground
            effectiveBg = state.foreground ?? .defaultForeground
        } else {
            effectiveFg = state.foreground
            effectiveBg = state.background
        }

        var attrs: [NSAttributedString.Key: Any] = [:]

        // 字体
        attrs[.font] = ThemeFonts.outputFont(theme: theme, bold: state.bold, italic: state.italic)

        // 前景色
        if let fg = effectiveFg {
            var color: NSColor = nsColor(fg, palette: palette,
                                         defaultForeground: defaultForeground,
                                         defaultBackground: defaultBackground)
            if state.dim {
                color = color.withAlphaComponent(0.6)
            }
            attrs[.foregroundColor] = color
        } else {
            var color: NSColor = defaultForeground
            if state.dim {
                color = color.withAlphaComponent(0.6)
            }
            attrs[.foregroundColor] = color
        }

        // 背景色
        if let bg = effectiveBg {
            attrs[.backgroundColor] = nsColor(bg, palette: palette,
                                              defaultForeground: defaultForeground,
                                              defaultBackground: defaultBackground)
        }

        // 下划线
        if state.underline {
            attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }

        return NSAttributedString(string: text, attributes: attrs)
    }

    // MARK: - 状态

    private struct SGRState {
        var foreground: ANSIColor? = nil
        var background: ANSIColor? = nil
        var bold = false
        var dim = false
        var italic = false
        var underline = false
        var reversed = false

        mutating func reset() {
            self = SGRState()
        }
    }

    private enum ANSIColor {
        case standard(Int, bright: Bool)
        case indexed(Int)
        case rgb(Int, Int, Int)
        case defaultForeground
        case defaultBackground
    }

    private static func nsColor(_ color: ANSIColor,
                                palette: ANSIPalette,
                                defaultForeground: NSColor,
                                defaultBackground: NSColor) -> NSColor {
        switch color {
        case .standard(let n, let bright):
            return ANSIPaletteResolver.standard(n, bright: bright, palette: palette)
        case .indexed(let idx):
            return ANSIPaletteResolver.indexed(idx, palette: palette)
        case .rgb(let r, let g, let b):
            return ANSIPaletteResolver.rgb(r, g, b)
        case .defaultForeground:
            return defaultForeground
        case .defaultBackground:
            return defaultBackground
        }
    }

    // MARK: - SGR 应用

    private static func applySGR(_ params: String, to state: inout SGRState) {
        let codes: [Int] = params.isEmpty
            ? [0]
            : params.split(separator: ";", omittingEmptySubsequences: false).map { Int($0) ?? 0 }

        var i = 0
        while i < codes.count {
            let code = codes[i]
            switch code {
            case 0:
                state.reset()
            case 1:
                state.bold = true
            case 2:
                state.dim = true
            case 3:
                state.italic = true
            case 4:
                state.underline = true
            case 7:
                state.reversed = true
            case 21, 22:
                state.bold = false
                state.dim = false
            case 23:
                state.italic = false
            case 24:
                state.underline = false
            case 27:
                state.reversed = false

            case 30...37:
                state.foreground = .standard(code - 30, bright: false)
            case 39:
                state.foreground = nil
            case 40...47:
                state.background = .standard(code - 40, bright: false)
            case 49:
                state.background = nil
            case 90...97:
                state.foreground = .standard(code - 90, bright: true)
            case 100...107:
                state.background = .standard(code - 100, bright: true)

            case 38, 48:
                if i + 1 < codes.count {
                    let mode = codes[i + 1]
                    if mode == 5, i + 2 < codes.count {
                        let n = codes[i + 2]
                        let color = ANSIColor.indexed(n)
                        if code == 38 { state.foreground = color } else { state.background = color }
                        i += 2
                    } else if mode == 2, i + 4 < codes.count {
                        let r = codes[i + 2]
                        let g = codes[i + 3]
                        let b = codes[i + 4]
                        let color = ANSIColor.rgb(r, g, b)
                        if code == 38 { state.foreground = color } else { state.background = color }
                        i += 4
                    } else if i + 3 < codes.count {
                        // 简写 38;R;G;B
                        let r = codes[i + 1]
                        let g = codes[i + 2]
                        let b = codes[i + 3]
                        let color = ANSIColor.rgb(r, g, b)
                        if code == 38 { state.foreground = color } else { state.background = color }
                        i += 3
                    }
                }

            default:
                break
            }
            i += 1
        }
    }

}
