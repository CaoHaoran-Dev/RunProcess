//
//  ThemeStore.swift
//  RunProcess
//
//  外观 › 个性化主题的读写。
//  当前生效的配置在 Preferences/theme.yml；导入的预设放 Preferences/Themes/；
//  背景图副本放 Preferences/Backgrounds/。目录随构建（Beta / Debug）隔离。
//

import Foundation
import SwiftUI
import Combine
import Yams

enum ThemeStoreError: LocalizedError {
    case unsupportedVersion(Int)
    case invalidContent(String)
    case unableToRead
    case unableToWrite(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            return String(format: NSLocalizedString("theme.error.version", comment: ""), version)
        case .invalidContent(let detail):
            return NSLocalizedString("theme.error.invalid", comment: "") + " " + detail
        case .unableToRead:
            return NSLocalizedString("theme.error.read", comment: "")
        case .unableToWrite(let detail):
            return NSLocalizedString("theme.error.write", comment: "") + " " + detail
        }
    }
}

final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()

    @Published private(set) var theme: ThemeConfig
    /// 读取 theme.yml 失败时的提示（界面顶部显示，不打断使用）。
    @Published private(set) var loadWarning: String?
    /// 内置默认 + Preferences/Themes 里的预设（缓存，避免拖动滑杆时反复读盘）。
    @Published private(set) var presets: [ThemePreset] = []

    let preferencesDirectory: URL

    private var pendingSave: DispatchWorkItem?

    // MARK: - 地址

    static func defaultPreferencesDirectory() -> URL {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!
        return appSupport
            .appendingPathComponent(AppEnvironment.appSupportFolderName, isDirectory: true)
            .appendingPathComponent("Preferences", isDirectory: true)
    }

    var themeFileURL: URL { preferencesDirectory.appendingPathComponent("theme.yml") }
    var themesDirectory: URL { preferencesDirectory.appendingPathComponent("Themes", isDirectory: true) }
    var backgroundsDirectory: URL { preferencesDirectory.appendingPathComponent("Backgrounds", isDirectory: true) }

    // MARK: - 初始化

    init(preferencesDirectory: URL? = nil, legacy: LegacyThemeSnapshot? = nil) {
        let snapshot = legacy ?? LegacyThemeSnapshot.current
        let dir = preferencesDirectory ?? Self.defaultPreferencesDirectory()
        self.preferencesDirectory = dir
        self.theme = .builtinDefault
        self.loadWarning = nil

        prepareDirectories()
        loadInitialTheme(legacy: snapshot)
        presets = loadPresets()
    }

    private func prepareDirectories() {
        let fm = FileManager.default
        for url in [preferencesDirectory, themesDirectory, backgroundsDirectory] {
            try? fm.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    private func loadInitialTheme(legacy: LegacyThemeSnapshot) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: themeFileURL.path) else {
            theme = ThemeConfig.migrated(from: legacy)
            writeTheme(theme, to: themeFileURL)
            return
        }

        do {
            let text = try String(contentsOf: themeFileURL, encoding: .utf8)
            guard Self.looksLikeTheme(text) else {
                throw ThemeStoreError.invalidContent(NSLocalizedString("theme.error.notTheme", comment: ""))
            }
            let decoded = try YAMLDecoder().decode(ThemeConfig.self, from: text)
            guard decoded.version <= 1 else {
                throw ThemeStoreError.unsupportedVersion(decoded.version)
            }
            theme = decoded.normalized()
            loadWarning = nil
        } catch {
            // 绝不静默覆盖用户的文件：先备份，再用默认主题继续。
            let backupName = "theme.invalid-\(Int(Date().timeIntervalSince1970)).yml"
            try? fm.copyItem(
                at: themeFileURL,
                to: preferencesDirectory.appendingPathComponent(backupName)
            )
            theme = ThemeConfig.migrated(from: legacy)
            loadWarning = String(
                format: NSLocalizedString("theme.warning.loadFailed", comment: ""),
                backupName as NSString
            )
        }
    }

    // MARK: - 修改

    /// 所有界面修改都走这里：立即发布 + 延迟落盘。
    func update(_ mutate: (inout ThemeConfig) -> Void) {
        var next = theme
        mutate(&next)
        next = next.normalized()
        guard next != theme else { return }
        theme = next
        scheduleSave()
    }

    func setTheme(_ config: ThemeConfig) {
        let next = config.normalized()
        guard next != theme else { return }
        theme = next
        scheduleSave()
    }

    func resetToDefault() {
        setTheme(.builtinDefault)
    }

    /// 立刻把当前主题写入 theme.yml（取消尚未执行的防抖任务）。
    func flush() {
        pendingSave?.cancel()
        pendingSave = nil
        writeTheme(theme, to: themeFileURL)
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        let snapshot = theme
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingSave = nil
            self.writeTheme(snapshot, to: self.themeFileURL)
        }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    /// 外部编辑 theme.yml 后调用。解析失败保留内存里的当前主题并给提示。
    @discardableResult
    func reloadFromDisk() -> Bool {
        do {
            let text = try String(contentsOf: themeFileURL, encoding: .utf8)
            let decoded = try YAMLDecoder().decode(ThemeConfig.self, from: text)
            guard decoded.version <= 1 else {
                loadWarning = String(
                    format: NSLocalizedString("theme.error.version", comment: ""),
                    decoded.version
                )
                return false
            }
            theme = decoded.normalized()
            loadWarning = nil
            return true
        } catch {
            loadWarning = NSLocalizedString("theme.error.invalid", comment: "")
                + " " + error.localizedDescription
            return false
        }
    }

    private func writeTheme(_ config: ThemeConfig, to url: URL) {
        do {
            try Self.writeYAML(config, to: url)
        } catch {
            loadWarning = NSLocalizedString("theme.error.write", comment: "")
                + " " + error.localizedDescription
        }
    }

    /// 导入的文件至少要长得像主题配置，避免随便一个 YAML 都被当成默认主题接受。
    private static func looksLikeTheme(_ text: String) -> Bool {
        guard let object = (try? Yams.load(yaml: text)) as? [String: Any] else { return false }
        let knownKeys: Set<String> = ["version", "text", "window", "ansi", "layout"]
        return !knownKeys.isDisjoint(with: object.keys)
    }

    private static let fileHeader = """
    # RunProcess 外观主题
    #
    # 由「设置 → 外观」生成，也可以手动编辑后回到该页面点「重新载入」。
    # 颜色使用 #RRGGBB；text 的 font 留空表示系统等宽字体。
    # 内边距与字号都有范围限制，越界值会被收敛。

    """

    private static func writeYAML(_ config: ThemeConfig, to url: URL) throws {
        let encoder = YAMLEncoder()
        encoder.options.indent = 2
        let yaml = prettyNumbers(try encoder.encode(config))
        try (fileHeader + yaml).write(to: url, atomically: true, encoding: .utf8)
    }

    /// Yams 会把 18.0 写成 `1.8e+1`。为了让 theme.yml 可以顺手手动编辑，
    /// 把字号 / 透明度 / 内边距这几个数值改回普通写法。
    private static func prettyNumbers(_ yaml: String) -> String {
        let pattern = #"(?m)^(\s*(?:size|backgroundImageOpacity|horizontalPadding): )(\S+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return yaml }
        let original = yaml as NSString
        let matches = regex.matches(in: yaml, range: NSRange(location: 0, length: original.length))
        var result = yaml
        for match in matches.reversed() {
            let value = original.substring(with: match.range(at: 2))
            guard value.contains("e") || value.contains("E"),
                  let number = Double(value) else { continue }
            let formatted: String
            if abs(number.rounded() - number) < 0.000001 {
                formatted = String(Int(number.rounded()))
            } else {
                var text = String(format: "%.4f", number)
                while text.hasSuffix("0") { text.removeLast() }
                if text.hasSuffix(".") { text.removeLast() }
                formatted = text
            }
            let prefix = original.substring(with: match.range(at: 1))
            result = (result as NSString).replacingCharacters(in: match.range, with: prefix + formatted)
        }
        return result
    }

    // MARK: - 预设

    func refreshPresets() {
        presets = loadPresets()
    }

    private func loadPresets() -> [ThemePreset] {
        var entries: [ThemePreset] = [
            ThemePreset(
                id: ThemePreset.builtinID,
                name: NSLocalizedString("theme.preset.default", comment: ""),
                theme: .builtinDefault
            )
        ]
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: themesDirectory,
            includingPropertiesForKeys: nil
        ) else { return entries }

        let presets = urls
            .filter { $0.pathExtension.lowercased() == "yml" }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
            .compactMap { url -> ThemePreset? in
                guard let text = try? String(contentsOf: url, encoding: .utf8),
                      let decoded = try? YAMLDecoder().decode(ThemeConfig.self, from: text),
                      decoded.version <= 1 else { return nil }
                return ThemePreset(
                    id: url.lastPathComponent,
                    name: url.deletingPathExtension().lastPathComponent,
                    theme: decoded.normalized()
                )
            }
        return entries + presets
    }

    /// 当前主题等于某个预设时返回它的 id，否则返回 `custom`。
    func currentPresetID() -> String {
        let normalized = theme.normalized()
        for entry in presets {
            if let presetTheme = entry.theme, presetTheme.normalized() == normalized {
                return entry.id
            }
        }
        return "custom"
    }

    func applyPreset(id: String) {
        if id == ThemePreset.builtinID {
            setTheme(.builtinDefault)
            return
        }
        guard let entry = presets.first(where: { $0.id == id }),
              let config = entry.theme else { return }
        setTheme(config)
    }

    // MARK: - 导入 / 导出

    /// 导入一个主题 YAML：校验通过后保存为预设并立即应用。
    /// 返回非 nil 表示有需要告知用户的提示（例如背景图缺失）。
    @discardableResult
    func importTheme(from url: URL) throws -> String? {
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw ThemeStoreError.unableToRead
        }

        guard Self.looksLikeTheme(text) else {
            throw ThemeStoreError.invalidContent(NSLocalizedString("theme.error.notTheme", comment: ""))
        }

        var imported: ThemeConfig
        do {
            imported = try YAMLDecoder().decode(ThemeConfig.self, from: text)
        } catch {
            throw ThemeStoreError.invalidContent(error.localizedDescription)
        }
        guard imported.version <= 1 else {
            throw ThemeStoreError.unsupportedVersion(imported.version)
        }
        imported = imported.normalized()

        var warning: String?
        if let rawImage = imported.window.backgroundImage, !rawImage.isEmpty {
            let sourceDir = url.deletingLastPathComponent()
            let candidates = [
                sourceDir.appendingPathComponent(rawImage),
                preferencesDirectory.appendingPathComponent(rawImage)
            ]
            if let source = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }),
               let copied = try? copyBackgroundImageToStore(from: source) {
                imported.window.backgroundImage = "Backgrounds/\(copied.lastPathComponent)"
            } else {
                imported.window.backgroundImage = nil
                warning = NSLocalizedString("theme.import.missingImage", comment: "")
            }
        }

        // 存进 Themes，下次可以从预设列表选回。
        let name = url.deletingPathExtension().lastPathComponent
        let presetURL = themesDirectory.appendingPathComponent(name + ".yml")
        do {
            try Self.writeYAML(imported, to: presetURL)
        } catch {
            throw ThemeStoreError.unableToWrite(error.localizedDescription)
        }

        refreshPresets()
        theme = imported
        scheduleSave()
        return warning
    }

    /// 导出当前主题；如果用了背景图，把图片复制到 yml 同目录并改为相对文件名。
    func exportTheme(to url: URL) throws {
        var exported = theme
        if let imageURL = backgroundImageURL {
            let base = url.deletingPathExtension().lastPathComponent
            let ext = imageURL.pathExtension.isEmpty ? "png" : imageURL.pathExtension
            let dest = url.deletingLastPathComponent()
                .appendingPathComponent("\(base).bg.\(ext)")
            do {
                if FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.removeItem(at: dest)
                }
                try FileManager.default.copyItem(at: imageURL, to: dest)
            } catch {
                throw ThemeStoreError.unableToWrite(error.localizedDescription)
            }
            exported.window.backgroundImage = dest.lastPathComponent
        }
        do {
            try Self.writeYAML(exported, to: url)
        } catch {
            throw ThemeStoreError.unableToWrite(error.localizedDescription)
        }
    }

    // MARK: - 背景图

    var backgroundImageURL: URL? {
        guard let relative = theme.window.backgroundImage, !relative.isEmpty else { return nil }
        let base = preferencesDirectory.standardizedFileURL
        let url = preferencesDirectory.appendingPathComponent(relative).standardizedFileURL
        guard url.path.hasPrefix(base.path + "/"),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    /// 选择一张新背景图：复制进 App 数据目录，原图之后被移动/删除也不受影响。
    func setBackgroundImage(from url: URL) throws {
        guard let copied = try? copyBackgroundImageToStore(from: url) else {
            throw ThemeStoreError.unableToWrite(url.lastPathComponent)
        }
        update { config in
            config.window.backgroundImage = "Backgrounds/\(copied.lastPathComponent)"
            if config.window.backgroundImageOpacity <= 0.01 {
                config.window.backgroundImageOpacity = 0.35
            }
        }
    }

    func clearBackgroundImage() {
        update { $0.window.backgroundImage = nil }
    }

    private func copyBackgroundImageToStore(from url: URL) throws -> URL {
        try FileManager.default.createDirectory(at: backgroundsDirectory, withIntermediateDirectories: true)
        let ext = url.pathExtension.isEmpty ? "png" : url.pathExtension
        let dest = backgroundsDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
        try FileManager.default.copyItem(at: url, to: dest)
        return dest
    }
}
