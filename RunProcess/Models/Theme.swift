//
//  Theme.swift
//  RunProcess
//
//  外观 › 个性化主题的数据模型。
//  当前生效的主题保存在 App 数据目录的 Preferences/theme.yml。
//

import Foundation
import SwiftUI
internal import AppKit

// MARK: - 十六进制颜色

/// 主题里的颜色都以 `#RRGGBB`（或 `#RRGGBBAA`）保存。
enum ThemeHexColor {
    static func normalized(_ raw: String?) -> String? {
        guard let raw else { return nil }
        var hex = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6 || hex.count == 8,
              hex.allSatisfy({ $0.isHexDigit }) else { return nil }
        return "#" + hex.uppercased()
    }

    static func isValid(_ raw: String?) -> Bool {
        normalized(raw) != nil
    }

    static func components(_ raw: String?) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat)? {
        guard let hex = normalized(raw)?.dropFirst(),
              let value = UInt32(hex, radix: 16) else { return nil }
        if hex.count == 6 {
            return (CGFloat((value >> 16) & 0xFF) / 255,
                    CGFloat((value >> 8) & 0xFF) / 255,
                    CGFloat(value & 0xFF) / 255,
                    1)
        }
        return (CGFloat((value >> 24) & 0xFF) / 255,
                CGFloat((value >> 16) & 0xFF) / 255,
                CGFloat((value >> 8) & 0xFF) / 255,
                CGFloat(value & 0xFF) / 255)
    }

    static func nsColor(_ raw: String?) -> NSColor? {
        guard let c = components(raw) else { return nil }
        return NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: c.a)
    }

    static func color(_ raw: String?) -> Color? {
        guard let nsColor = nsColor(raw) else { return nil }
        return Color(nsColor: nsColor)
    }

    static func hex(_ color: NSColor) -> String? {
        guard let c = color.usingColorSpace(.sRGB) else { return nil }
        let r = Int((min(max(c.redComponent, 0), 1) * 255).rounded())
        let g = Int((min(max(c.greenComponent, 0), 1) * 255).rounded())
        let b = Int((min(max(c.blueComponent, 0), 1) * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    static func hex(_ color: Color) -> String? {
        guard let ns = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        return hex(ns)
    }
}

// MARK: - 文字

struct ThemeTextStyle: Codable, Equatable {
    /// 字体家族名；nil 表示系统等宽字体。
    var font: String?
    var size: Double
    /// `#RRGGBB`；nil 表示跟随系统。
    var color: String?

    init(font: String? = nil, size: Double, color: String? = nil) {
        self.font = font
        self.size = size
        self.color = color
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        font = try c.decodeIfPresent(String.self, forKey: .font)
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? 13
        color = try c.decodeIfPresent(String.self, forKey: .color)
    }
}

struct ThemeTextSettings: Codable, Equatable {
    var input: ThemeTextStyle
    var output: ThemeTextStyle
    var terminal: ThemeTextStyle

    init(input: ThemeTextStyle = ThemeTextStyle(size: 18),
         output: ThemeTextStyle = ThemeTextStyle(size: 13),
         terminal: ThemeTextStyle = ThemeTextStyle(size: 13)) {
        self.input = input
        self.output = output
        self.terminal = terminal
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        input = try c.decodeIfPresent(ThemeTextStyle.self, forKey: .input) ?? ThemeTextStyle(size: 18)
        output = try c.decodeIfPresent(ThemeTextStyle.self, forKey: .output) ?? ThemeTextStyle(size: 13)
        terminal = try c.decodeIfPresent(ThemeTextStyle.self, forKey: .terminal) ?? ThemeTextStyle(size: 13)
    }
}

/// 文字设置的三个对象。
enum ThemeTextTarget: String, CaseIterable, Identifiable {
    case input
    case output
    case terminal

    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .input:    return "theme.text.target.input"
        case .output:   return "theme.text.target.output"
        case .terminal: return "theme.text.target.terminal"
        }
    }
}

// MARK: - 窗口

struct ThemeWindowSettings: Codable, Equatable {
    var material: AppearanceStyle
    /// `#RRGGBB`；nil 表示跟随系统强调色。
    var accent: String?
    /// 相对 Preferences 目录的背景图路径，例如 `Backgrounds/xxx.png`。
    var backgroundImage: String?
    var backgroundImageOpacity: Double

    init(material: AppearanceStyle = AppSettings.defaultAppearanceStyle,
         accent: String? = nil,
         backgroundImage: String? = nil,
         backgroundImageOpacity: Double = 0.35) {
        self.material = material
        self.accent = accent
        self.backgroundImage = backgroundImage
        self.backgroundImageOpacity = backgroundImageOpacity
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawMaterial = try c.decodeIfPresent(String.self, forKey: .material) ?? ""
        material = AppearanceStyle(rawValue: rawMaterial) ?? AppSettings.defaultAppearanceStyle
        accent = try c.decodeIfPresent(String.self, forKey: .accent)
        backgroundImage = try c.decodeIfPresent(String.self, forKey: .backgroundImage)
        backgroundImageOpacity = try c.decodeIfPresent(Double.self, forKey: .backgroundImageOpacity) ?? 0.35
    }

    private enum CodingKeys: String, CodingKey {
        case material, accent, backgroundImage, backgroundImageOpacity
    }
}

// MARK: - ANSI 调色板

struct ANSIPalette: Codable, Equatable {
    var normal: [String]
    var bright: [String]

    static let systemDark = ANSIPalette(
        normal: ["#595959", "#F25959", "#66D966", "#F2CC59", "#66A6F2", "#D980E6", "#66D9E6", "#D9D9D9"],
        bright: ["#8C8C8C", "#FF8080", "#8CFF8C", "#FFF28C", "#8CCCFF", "#F2B2FF", "#8CFFFF", "#FFFFFF"]
    )

    static let systemLight = ANSIPalette(
        normal: ["#262626", "#BF2626", "#268C26", "#A6800D", "#2659BF", "#9933A6", "#1A808C", "#8C8C8C"],
        bright: ["#666666", "#E64040", "#33B233", "#CCA61A", "#4080E6", "#BF59CC", "#26A6B2", "#1A1A1A"]
    )

    static let slotNames = ["black", "red", "green", "yellow", "blue", "magenta", "cyan", "white"]

    init(normal: [String], bright: [String]) {
        self.normal = normal
        self.bright = bright
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        normal = try c.decodeIfPresent([String].self, forKey: .normal) ?? ANSIPalette.systemLight.normal
        bright = try c.decodeIfPresent([String].self, forKey: .bright) ?? ANSIPalette.systemLight.bright
    }

    func normalized(fallback: ANSIPalette) -> ANSIPalette {
        func fix(_ values: [String], _ fallbackValues: [String]) -> [String] {
            guard values.count == 8 else { return fallbackValues }
            return values.enumerated().map { index, value in
                ThemeHexColor.normalized(value) ?? fallbackValues[index]
            }
        }
        return ANSIPalette(normal: fix(normal, fallback.normal), bright: fix(bright, fallback.bright))
    }

    var nsNormal: [NSColor] {
        normal.map { ThemeHexColor.nsColor($0) ?? .labelColor }
    }

    var nsBright: [NSColor] {
        bright.map { ThemeHexColor.nsColor($0) ?? .labelColor }
    }
}

struct ThemeANSISettings: Codable, Equatable {
    var enabled: Bool
    var scheme: AppSettings.OutputColorScheme
    var light: ANSIPalette
    var dark: ANSIPalette

    init(enabled: Bool = true,
         scheme: AppSettings.OutputColorScheme = .auto,
         light: ANSIPalette = .systemLight,
         dark: ANSIPalette = .systemDark) {
        self.enabled = enabled
        self.scheme = scheme
        self.light = light
        self.dark = dark
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        let rawScheme = try c.decodeIfPresent(String.self, forKey: .scheme) ?? ""
        scheme = AppSettings.OutputColorScheme(rawValue: rawScheme) ?? .auto
        light = try c.decodeIfPresent(ANSIPalette.self, forKey: .light) ?? .systemLight
        dark = try c.decodeIfPresent(ANSIPalette.self, forKey: .dark) ?? .systemDark
    }
}

/// ANSI 调色板解析：普通输出与 PTY 终端共用的颜色查找。
enum ANSIPaletteResolver {
    static func standard(_ index: Int, bright: Bool, palette: ANSIPalette) -> NSColor {
        let i = min(max(index, 0), 7)
        return bright ? palette.nsBright[i] : palette.nsNormal[i]
    }

    static func indexed(_ n: Int, palette: ANSIPalette) -> NSColor {
        if n < 0 { return .labelColor }
        if n < 8 { return standard(n, bright: false, palette: palette) }
        if n < 16 { return standard(n - 8, bright: true, palette: palette) }
        if n < 232 {
            let i = n - 16
            let r = CGFloat((i / 36) % 6) / 5.0
            let g = CGFloat((i / 6) % 6) / 5.0
            let b = CGFloat(i % 6) / 5.0
            return NSColor(red: r, green: g, blue: b, alpha: 1.0)
        }
        let v = CGFloat(n - 232) / 23.0
        return NSColor(white: v, alpha: 1.0)
    }

    static func rgb(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
        NSColor(red: CGFloat(min(max(r, 0), 255)) / 255.0,
                green: CGFloat(min(max(g, 0), 255)) / 255.0,
                blue: CGFloat(min(max(b, 0), 255)) / 255.0,
                alpha: 1.0)
    }
}

/// 系统外观（浅色 / 深色）判定，与旧 ANSIParser 的逻辑保持一致。
enum ThemeSystemAppearance {
    static func isDark() -> Bool {
        if let appearance = NSApp.keyWindow?.effectiveAppearance
            ?? NSApp.mainWindow?.effectiveAppearance {
            return appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
        return NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    static func scheme(for preference: AppSettings.OutputColorScheme) -> ColorScheme {
        switch preference {
        case .dark:  return .dark
        case .light: return .light
        case .auto:  return isDark() ? .dark : .light
        }
    }
}

// MARK: - 布局

enum ThemeDensity: String, Codable, CaseIterable {
    case relaxed
    case standard
    case compact
    case custom

    var displayNameKey: String {
        switch self {
        case .relaxed:  return "theme.density.relaxed"
        case .standard: return "theme.density.standard"
        case .compact:  return "theme.density.compact"
        case .custom:   return "theme.density.custom"
        }
    }
}

struct ThemeLayoutSettings: Codable, Equatable {
    var density: ThemeDensity
    /// 仅「自定…」密度下使用的窗口内容内边距。
    var horizontalPadding: Double?

    init(density: ThemeDensity = .standard, horizontalPadding: Double? = nil) {
        self.density = density
        self.horizontalPadding = horizontalPadding
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawDensity = try c.decodeIfPresent(String.self, forKey: .density) ?? ""
        density = ThemeDensity(rawValue: rawDensity) ?? .standard
        horizontalPadding = try c.decodeIfPresent(Double.self, forKey: .horizontalPadding)
    }
}

struct ThemeMetrics {
    let density: ThemeDensity
    let customPadding: Double?

    var isCompact: Bool { density == .compact }

    var outerPadding: CGFloat {
        switch density {
        case .relaxed:  return 24
        case .standard: return 20
        case .compact:  return 14
        case .custom:   return CGFloat(customPadding ?? 20)
        }
    }

    var spacing: CGFloat {
        switch density {
        case .relaxed:  return 14
        case .compact:  return 8
        default:        return 12
        }
    }

    var inputHorizontalPadding: CGFloat { max(8, outerPadding - 4) }
    var inputVerticalPadding: CGFloat { isCompact ? 6 : 8 }
    var controlHeight: CGFloat { isCompact ? 36 : (density == .relaxed ? 48 : 44) }
    var terminalOuterPadding: CGFloat { isCompact ? 8 : 12 }
    var liteRowHeight: CGFloat { isCompact ? 48 : (density == .relaxed ? 64 : 56) }
    var liteOuterPadding: CGFloat { outerPadding }
    var outputVerticalPadding: CGFloat { isCompact ? 8 : 12 }
}

// MARK: - 主题

struct ThemeConfig: Codable, Equatable {
    var version: Int
    var text: ThemeTextSettings
    var window: ThemeWindowSettings
    var ansi: ThemeANSISettings
    var layout: ThemeLayoutSettings

    init(version: Int = 1,
         text: ThemeTextSettings = ThemeTextSettings(),
         window: ThemeWindowSettings = ThemeWindowSettings(),
         ansi: ThemeANSISettings = ThemeANSISettings(),
         layout: ThemeLayoutSettings = ThemeLayoutSettings()) {
        self.version = version
        self.text = text
        self.window = window
        self.ansi = ansi
        self.layout = layout
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        text = try c.decodeIfPresent(ThemeTextSettings.self, forKey: .text) ?? ThemeTextSettings()
        window = try c.decodeIfPresent(ThemeWindowSettings.self, forKey: .window) ?? ThemeWindowSettings()
        ansi = try c.decodeIfPresent(ThemeANSISettings.self, forKey: .ansi) ?? ThemeANSISettings()
        layout = try c.decodeIfPresent(ThemeLayoutSettings.self, forKey: .layout) ?? ThemeLayoutSettings()
    }

    /// 内置默认主题：不参考旧的 UserDefaults 值。
    static var builtinDefault: ThemeConfig {
        ThemeConfig(
            window: ThemeWindowSettings(material: AppSettings.defaultAppearanceStyle)
        )
    }

    /// 首次生成 theme.yml 时，沿用旧版外观设置里的三个值。
    static func migrated(from legacy: LegacyThemeSnapshot) -> ThemeConfig {
        var config = ThemeConfig.builtinDefault
        config.window.material = legacy.appearanceStyle
        config.ansi.enabled = legacy.outputColorsEnabled
        config.ansi.scheme = legacy.outputColorScheme
        return config
    }

    /// 数值范围收敛，非法颜色回退到系统默认。
    func normalized() -> ThemeConfig {
        var copy = self
        copy.version = 1

        copy.text.input.size = min(max(copy.text.input.size, 12), 32)
        copy.text.output.size = min(max(copy.text.output.size, 10), 24)
        copy.text.terminal.size = min(max(copy.text.terminal.size, 10), 24)

        for keyPath in [
            \ThemeConfig.text.input.color,
            \ThemeConfig.text.output.color,
            \ThemeConfig.text.terminal.color,
            \ThemeConfig.window.accent
        ] {
            if let raw = copy[keyPath: keyPath], !ThemeHexColor.isValid(raw) {
                copy[keyPath: keyPath] = nil
            } else if let raw = copy[keyPath: keyPath] {
                copy[keyPath: keyPath] = ThemeHexColor.normalized(raw)
            }
        }

        copy.window.backgroundImageOpacity = min(max(copy.window.backgroundImageOpacity, 0), 1)
        if copy.window.material == .liquidGlass && !AppearanceStyle.liquidGlass.isSupported {
            copy.window.material = .frostedGlass
        }

        copy.ansi.light = copy.ansi.light.normalized(fallback: .systemLight)
        copy.ansi.dark = copy.ansi.dark.normalized(fallback: .systemDark)

        if copy.layout.density == .custom {
            copy.layout.horizontalPadding = min(max(copy.layout.horizontalPadding ?? 20, 8), 32)
        }

        return copy
    }

    var metrics: ThemeMetrics {
        ThemeMetrics(density: layout.density, customPadding: layout.horizontalPadding)
    }

    /// 命令输入行高度：至少标准控件高度，字号变大时跟着长高。
    var inputRowHeight: CGFloat {
        max(metrics.controlHeight,
            ThemeFonts.inputLineHeight(theme: self) + metrics.inputVerticalPadding * 2)
    }

    /// Lite 模式顶部输入行的高度。
    var liteRowHeight: CGFloat {
        max(metrics.liteRowHeight, inputRowHeight)
    }

    /// Classic 没有输出时的窗口高度（140 是 44pt 行高下的基准值）。
    var classicEmptyHeight: CGFloat {
        140 + classicHeightDelta
    }

    /// 与 44pt 行高、20pt 内边距的基准相比增加的高度。
    var classicHeightDelta: CGFloat {
        (inputRowHeight - 44) + (metrics.spacing - 12) * 2 + (metrics.outerPadding - 20) * 2
    }

    var effectiveMaterial: AppearanceStyle {
        if window.material == .liquidGlass && !AppearanceStyle.liquidGlass.isSupported {
            return .frostedGlass
        }
        return window.material
    }

    var accentSwiftUIColor: Color {
        ThemeHexColor.color(window.accent) ?? .accentColor
    }

    var accentNSColor: NSColor {
        ThemeHexColor.nsColor(window.accent) ?? .controlAccentColor
    }

    /// 当前外观下生效的 ANSI 调色板（按 ansi.scheme 决定浅色 / 深色）。
    func effectiveANSIPalette() -> ANSIPalette {
        switch ansi.scheme {
        case .light: return ansi.light
        case .dark:  return ansi.dark
        case .auto:  return ThemeSystemAppearance.isDark() ? ansi.dark : ansi.light
        }
    }

    func textSettings(for target: ThemeTextTarget) -> ThemeTextStyle {
        switch target {
        case .input:    return text.input
        case .output:   return text.output
        case .terminal: return text.terminal
        }
    }

    func textColor(for target: ThemeTextTarget) -> NSColor {
        ThemeHexColor.nsColor(textSettings(for: target).color) ?? NSColor.labelColor
    }

    func resolvedANSIColor(_ color: String?, fallback: NSColor) -> NSColor {
        ThemeHexColor.nsColor(color) ?? fallback
    }
}

// MARK: - 字体

/// 主题字体解析。字体缺失或非法时回退到系统等宽。
enum ThemeFonts {
    static func availableFixedPitchFamilies() -> [String] {
        let manager = NSFontManager.shared
        return manager.availableFontFamilies.filter { family in
            guard let font = manager.font(withFamily: family, traits: [], weight: 5, size: 13)
                    ?? NSFont(name: family, size: 13) else { return false }
            return font.isFixedPitch
        }.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static func regular(family: String?, size: CGFloat) -> NSFont {
        if let family, !family.isEmpty, let font = NSFont(name: family, size: size) {
            return font
        }
        return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    }

    static func bold(family: String?, size: CGFloat) -> NSFont {
        if let family, !family.isEmpty, let base = NSFont(name: family, size: size) {
            return NSFontManager.shared.convert(base, toHaveTrait: .boldFontMask)
        }
        return NSFont.monospacedSystemFont(ofSize: size, weight: .bold)
    }

    static func italic(family: String?, size: CGFloat) -> NSFont {
        if let family, !family.isEmpty, let base = NSFont(name: family, size: size) {
            let converted = NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask)
            if converted.fontName != base.fontName { return converted }
        }
        let base = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        let descriptor = base.fontDescriptor.withSymbolicTraits(.italic)
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    static func inputFont(theme: ThemeConfig) -> NSFont {
        regular(family: theme.text.input.font, size: CGFloat(theme.text.input.size))
    }

    static func outputFont(theme: ThemeConfig, bold: Bool = false, italic: Bool = false) -> NSFont {
        styledFont(family: theme.text.output.font, size: CGFloat(theme.text.output.size),
                   bold: bold, italic: italic)
    }

    static func terminalFont(theme: ThemeConfig, bold: Bool = false, italic: Bool = false) -> NSFont {
        styledFont(family: theme.text.terminal.font, size: CGFloat(theme.text.terminal.size),
                   bold: bold, italic: italic)
    }

    private static func styledFont(family: String?, size: CGFloat, bold: Bool, italic: Bool) -> NSFont {
        var font: NSFont
        if bold {
            font = self.bold(family: family, size: size)
        } else if italic {
            font = self.italic(family: family, size: size)
        } else {
            font = regular(family: family, size: size)
        }
        if bold && italic {
            let descriptor = font.fontDescriptor.withSymbolicTraits(.italic)
            font = NSFont(descriptor: descriptor, size: size) ?? font
        }
        return font
    }

    /// 文字输入框的行高（随字号变化）。
    static func inputLineHeight(theme: ThemeConfig) -> CGFloat {
        max(28, ceil(CGFloat(theme.text.input.size) * 1.55))
    }

    /// 输出区每行的高度估算（随字号变化）。
    static func outputLineHeight(theme: ThemeConfig) -> CGFloat {
        let font = outputFont(theme: theme)
        return max(14, ceil(font.ascender - font.descender + font.leading) + 4)
    }
}

// MARK: - 旧版外观设置的快照（用于首次迁移）

struct LegacyThemeSnapshot {
    let appearanceStyle: AppearanceStyle
    let outputColorsEnabled: Bool
    let outputColorScheme: AppSettings.OutputColorScheme

    static var current: LegacyThemeSnapshot {
        LegacyThemeSnapshot(
            appearanceStyle: AppSettings.resolvedAppearanceStyle,
            outputColorsEnabled: AppSettings.outputColorsEnabled,
            outputColorScheme: AppSettings.outputColorScheme
        )
    }
}

// MARK: - 主题预设

struct ThemePreset: Identifiable, Equatable {
    let id: String
    let name: String
    let theme: ThemeConfig?

    static let builtinID = "__default__"
    var isBuiltin: Bool { id == Self.builtinID }
}

// MARK: - 主题包附加信息

/// `.rtp` 主题包内的 `info.yml`，也可保存在用户主题文件夹里作为属性。
struct ThemePackageInfo: Codable, Equatable {
    var formatVersion: Int
    var name: String?
    var author: String?
    var version: String?
    var description: String?
    var homepage: String?
    var license: String?

    init(formatVersion: Int = 1,
         name: String? = nil,
         author: String? = nil,
         version: String? = nil,
         description: String? = nil,
         homepage: String? = nil,
         license: String? = nil) {
        self.formatVersion = formatVersion
        self.name = name
        self.author = author
        self.version = version
        self.description = description
        self.homepage = homepage
        self.license = license
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        formatVersion = try c.decodeIfPresent(Int.self, forKey: .formatVersion) ?? 1
        name = try c.decodeIfPresent(String.self, forKey: .name)
        author = try c.decodeIfPresent(String.self, forKey: .author)
        version = try c.decodeIfPresent(String.self, forKey: .version)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        homepage = try c.decodeIfPresent(String.self, forKey: .homepage)
        license = try c.decodeIfPresent(String.self, forKey: .license)
    }

    /// 去掉首尾空白，空字段视为未填写。
    func normalized() -> ThemePackageInfo {
        func clean(_ value: String?) -> String? {
            guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !trimmed.isEmpty else { return nil }
            return trimmed
        }
        var copy = self
        copy.formatVersion = 1
        copy.name = clean(copy.name)
        copy.author = clean(copy.author)
        copy.version = clean(copy.version)
        copy.description = clean(copy.description)
        copy.homepage = clean(copy.homepage)
        copy.license = clean(copy.license)
        return copy
    }
}
