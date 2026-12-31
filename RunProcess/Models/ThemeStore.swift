//
//  ThemeStore.swift
//  RunProcess
//
//  外观 › 个性化主题的读写。
//  当前生效的配置在 Preferences/theme.yml；用户预设是 Themes/<名称>/ 文件夹，
//  内含 theme.yml、Backgrounds/ 和可选的 info.yml。导出为 .rtp 压缩包。
//  目录随构建（Beta / Debug）隔离。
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
    case invalidName
    case nameExists(String)
    case reservedName
    case builtinReadOnly
    case invalidPackage
    case archiveFailed(String)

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
        case .invalidName:
            return NSLocalizedString("theme.error.name.invalid", comment: "")
        case .nameExists(let name):
            return String(format: NSLocalizedString("theme.error.name.exists", comment: ""), name)
        case .reservedName:
            return NSLocalizedString("theme.error.name.reserved", comment: "")
        case .builtinReadOnly:
            return NSLocalizedString("theme.error.builtin", comment: "")
        case .invalidPackage:
            return NSLocalizedString("theme.error.package.invalid", comment: "")
        case .archiveFailed(let detail):
            let message = NSLocalizedString("theme.error.package.archive", comment: "")
            return detail.isEmpty ? message : message + " " + detail
        }
    }
}

final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()

    @Published private(set) var theme: ThemeConfig
    /// 当前显式选中的预设 id。内容相同的预设仅靠配置比对无法区分，需要单独记录。
    @Published private(set) var selectedPresetID: String? = nil
    /// 读取 theme.yml 失败时的提示（界面顶部显示，不打断使用）。
    @Published private(set) var loadWarning: String?
    /// 内置默认 + Preferences/Themes 里的预设（缓存，避免拖动滑杆时反复读盘）。
    @Published private(set) var presets: [ThemePreset] = []

    let preferencesDirectory: URL

    private var pendingSave: DispatchWorkItem?
    /// 记录显式选择的预设；theme.yml 仍只保存主题内容本身。
    private var selectionFileURL: URL {
        preferencesDirectory.appendingPathComponent(".theme-selection")
    }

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
    /// 未保存为预设的当前主题背景图目录（不再使用根 Preferences/Backgrounds）。
    var currentBackgroundsDirectory: URL {
        preferencesDirectory.appendingPathComponent("Current/Backgrounds", isDirectory: true)
    }
    private var legacyBackgroundsDirectory: URL {
        preferencesDirectory.appendingPathComponent("Backgrounds", isDirectory: true)
    }
    static let themeFileName = "theme.yml"
    static let infoFileName = "info.yml"

    // MARK: - 初始化

    init(preferencesDirectory: URL? = nil, legacy: LegacyThemeSnapshot? = nil) {
        let snapshot = legacy ?? LegacyThemeSnapshot.current
        let dir = preferencesDirectory ?? Self.defaultPreferencesDirectory()
        self.preferencesDirectory = dir
        self.theme = .builtinDefault
        self.loadWarning = nil

        prepareDirectories()
        migrateLegacyPresetFiles()
        loadInitialTheme(legacy: snapshot)
        presets = loadPresets()
        migrateActiveBackgroundFromLegacyRoot(selectedPresetID: resolvedPresetID(
            for: theme,
            storedID: readStoredPresetID()
        ))
        cleanupLegacyBackgroundsDirectoryIfUnused()
        selectedPresetID = resolvedPresetID(for: theme, storedID: readStoredPresetID())
        persistSelection()
    }

    private func prepareDirectories() {
        let fm = FileManager.default
        for url in [preferencesDirectory, themesDirectory, currentBackgroundsDirectory] {
            try? fm.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    /// 旧版当前主题引用 Preferences/Backgrounds/<file>。迁移到对应预设文件夹，
    /// 没有匹配预设时迁到 Current/Backgrounds/，随后删除根 Backgrounds 目录。
    private func migrateActiveBackgroundFromLegacyRoot(selectedPresetID: String?) {
        guard let relative = theme.window.backgroundImage,
              relative.hasPrefix("Backgrounds/") else { return }
        let fm = FileManager.default
        let fileName = URL(fileURLWithPath: relative).lastPathComponent
        let source = safeRelativeURL(relative, under: preferencesDirectory)
        var next = theme

        if let selectedPresetID,
           selectedPresetID != ThemePreset.builtinID,
           let preset = preset(withID: selectedPresetID),
           !preset.isBuiltin {
            let destination = presetDirectoryURL(for: preset.id)
                .appendingPathComponent("Backgrounds")
                .appendingPathComponent(fileName)
            if let source, fm.fileExists(atPath: source.path) {
                try? fm.createDirectory(
                    at: destination.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if !fm.fileExists(atPath: destination.path) {
                    try? fm.copyItem(at: source, to: destination)
                }
            }
            next.window.backgroundImage = "Themes/\(preset.id)/Backgrounds/\(fileName)"
        } else {
            let destination = currentBackgroundsDirectory.appendingPathComponent(fileName)
            if let source, fm.fileExists(atPath: source.path) {
                try? fm.createDirectory(at: currentBackgroundsDirectory, withIntermediateDirectories: true)
                if !fm.fileExists(atPath: destination.path) {
                    try? fm.copyItem(at: source, to: destination)
                }
            }
            next.window.backgroundImage = "Current/Backgrounds/\(fileName)"
        }

        if next != theme {
            theme = next
            writeTheme(theme, to: themeFileURL)
        }
    }

    /// 只有确认没有旧预设或当前主题再引用根 Backgrounds 时才删除该目录。
    private func cleanupLegacyBackgroundsDirectoryIfUnused() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: legacyBackgroundsDirectory.path) else { return }
        let remainingLegacyPresets = (try? fm.contentsOfDirectory(
            at: themesDirectory,
            includingPropertiesForKeys: nil
        ))?.contains { $0.pathExtension.lowercased() == "yml" } ?? false
        guard !remainingLegacyPresets else { return }
        if let relative = theme.window.backgroundImage, relative.hasPrefix("Backgrounds/") {
            return
        }
        try? fm.removeItem(at: legacyBackgroundsDirectory)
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
        let previousSelection = selectedPresetID
        theme = next
        if previousSelection.flatMap(preset(withID:))?.theme.map({
            configContentEqual($0, next)
        }) == true {
            // 仍然是原来选中的预设（例如预设文件被外部更新），保留选择。
        } else {
            setSelectedPresetID(resolvedPresetID(for: next, storedID: nil))
        }
        scheduleSave()
    }

    func setTheme(_ config: ThemeConfig) {
        applyTheme(config, selecting: nil)
    }

    func resetToDefault() {
        applyPreset(id: ThemePreset.builtinID)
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
            let next = decoded.normalized()
            theme = next
            if selectedPresetID.flatMap(preset(withID:))?.theme.map({
                configContentEqual($0, next)
            }) != true {
                setSelectedPresetID(resolvedPresetID(for: next, storedID: nil))
            }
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

    /// 旧版 Themes/<名称>.yml 自动迁移为 Themes/<名称>/theme.yml，并复制其背景图。
    private func migrateLegacyPresetFiles() {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: themesDirectory,
            includingPropertiesForKeys: nil
        ) else { return }

        for url in urls where url.pathExtension.lowercased() == "yml" {
            guard let baseName = Self.sanitizedPresetName(url.deletingPathExtension().lastPathComponent) else {
                continue
            }
            let folderName = uniquePresetFolderName(baseName)
            let folder = presetDirectoryURL(for: folderName)
            do {
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                if let text = try? String(contentsOf: url, encoding: .utf8),
                   let config = try? YAMLDecoder().decode(ThemeConfig.self, from: text),
                   let relative = config.window.backgroundImage,
                   let source = safeRelativeURL(relative, under: preferencesDirectory),
                   fm.fileExists(atPath: source.path),
                   let destination = safeRelativeURL(relative, under: folder) {
                    try? fm.createDirectory(at: destination.deletingLastPathComponent(),
                                            withIntermediateDirectories: true)
                    try? fm.copyItem(at: source, to: destination)
                }
                try fm.moveItem(at: url, to: folder.appendingPathComponent(Self.themeFileName))
            } catch {
                // 迁移失败时保留旧文件，不静默丢弃。
                if !fm.fileExists(atPath: folder.appendingPathComponent(Self.themeFileName).path) {
                    try? fm.removeItem(at: folder)
                }
            }
        }
    }

    private func loadPresets() -> [ThemePreset] {
        let entries: [ThemePreset] = [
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
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
            .compactMap { url -> ThemePreset? in
                let themeURL = url.appendingPathComponent(Self.themeFileName)
                guard fm.fileExists(atPath: themeURL.path),
                      let text = try? String(contentsOf: themeURL, encoding: .utf8),
                      let decoded = try? YAMLDecoder().decode(ThemeConfig.self, from: text),
                      decoded.version <= 1 else { return nil }
                return ThemePreset(
                    id: url.lastPathComponent,
                    name: url.lastPathComponent,
                    theme: decoded.normalized()
                )
            }
        return entries + presets
    }

    /// 当前主题对应的预设（包含内置默认主题）；没有匹配项时返回 nil。
    func currentPreset() -> ThemePreset? {
        let normalized = theme.normalized()
        if let selectedPresetID,
           let preset = preset(withID: selectedPresetID),
           let presetTheme = preset.theme,
           configContentEqual(presetTheme, normalized) {
            return preset
        }
        let matches: (ThemePreset) -> Bool = { entry in
            entry.theme.map { self.configContentEqual($0, normalized) } ?? false
        }
        // 用户保存的主题与默认主题内容相同时，优先选中用户保存的那一个。
        return presets.first { !$0.isBuiltin && matches($0) }
            ?? presets.first(where: matches)
    }

    /// 当前主题等于某个预设时返回它的 id，否则返回 `custom`。
    func currentPresetID() -> String {
        currentPreset()?.id ?? "custom"
    }

    func applyPreset(id: String) {
        if id == ThemePreset.builtinID {
            applyTheme(.builtinDefault, selecting: ThemePreset.builtinID)
            return
        }
        guard let entry = presets.first(where: { $0.id == id }),
              let config = entry.theme else { return }
        var activeConfig = config.normalized()
        if !entry.isBuiltin,
           let relative = activeConfig.window.backgroundImage,
           !relative.isEmpty {
            // 当前主题直接引用预设文件夹里的背景图，不再复制到根 Backgrounds。
            activeConfig.window.backgroundImage = "Themes/\(entry.id)/\(relative)"
        }
        applyTheme(activeConfig, selecting: id)
    }

    /// 应用主题内容；`presetID` 非 nil 时同时记录显式选择，
    /// 即使预设内容与当前主题完全相同也能切换「当前预设」。
    private func applyTheme(_ config: ThemeConfig, selecting presetID: String?) {
        let next = config.normalized()
        if next != theme {
            theme = next
            scheduleSave()
        }
        let resolved = presetID ?? resolvedPresetID(for: next, storedID: nil)
        setSelectedPresetID(resolved)
    }

    private func preset(withID id: String) -> ThemePreset? {
        presets.first { $0.id == id }
    }

    /// 比较主题内容时忽略背景图的存储位置（预设内、当前主题或历史副本），
    /// 只比较文件名，避免应用预设后因路径前缀不同而被当成自定义主题。
    private func configContentEqual(_ lhs: ThemeConfig, _ rhs: ThemeConfig) -> Bool {
        canonicalConfig(lhs) == canonicalConfig(rhs)
    }

    private func canonicalConfig(_ config: ThemeConfig) -> ThemeConfig {
        var copy = config.normalized()
        if let raw = copy.window.backgroundImage, !raw.isEmpty {
            let fileName = URL(fileURLWithPath: raw).lastPathComponent
            copy.window.backgroundImage = "Backgrounds/\(fileName)"
        } else {
            copy.window.backgroundImage = nil
        }
        return copy
    }

    /// 先信任显式选择（且内容仍匹配），否则按内容推断；内容相同的预设优先用户预设。
    private func resolvedPresetID(for config: ThemeConfig, storedID: String?) -> String? {
        let normalized = config.normalized()
        let migratedStoredID: String? = storedID.flatMap { raw in
            if preset(withID: raw) != nil { return raw }
            if raw.lowercased().hasSuffix(".yml") {
                let stem = String(raw.dropLast(4))
                if preset(withID: stem) != nil { return stem }
            }
            return raw
        }
        if let migratedStoredID,
           let preset = preset(withID: migratedStoredID),
           let presetTheme = preset.theme,
           configContentEqual(presetTheme, normalized) {
            return migratedStoredID
        }
        let matches = presets.filter { entry in
            entry.theme.map { self.configContentEqual($0, normalized) } ?? false
        }
        return matches.first { !$0.isBuiltin }?.id ?? matches.first?.id
    }

    private func setSelectedPresetID(_ id: String?) {
        guard selectedPresetID != id else { return }
        selectedPresetID = id
        persistSelection()
    }

    private func readStoredPresetID() -> String? {
        guard let raw = try? String(contentsOf: selectionFileURL, encoding: .utf8) else { return nil }
        let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return id.isEmpty ? nil : id
    }

    private func persistSelection() {
        guard let selectedPresetID else {
            try? FileManager.default.removeItem(at: selectionFileURL)
            return
        }
        try? (selectedPresetID + "\n").write(to: selectionFileURL, atomically: true, encoding: .utf8)
    }

    // MARK: - 保存 / 重命名 / 删除用户主题

    /// 把用户输入的名称收敛成可用的文件名，同时作为界面上的主题显示名。
    static func sanitizedPresetName(_ raw: String) -> String? {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|")
            .union(.controlCharacters)
            .union(.newlines)
        name = name.components(separatedBy: forbidden).joined()
        name = name.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines
            .union(CharacterSet(charactersIn: ".")))
        name = String(name.prefix(60))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        guard name.lowercased() != ThemePreset.builtinID.lowercased() else { return nil }
        return name
    }

    func presetDirectoryURL(for id: String) -> URL {
        themesDirectory.appendingPathComponent(id, isDirectory: true)
    }

    private func uniquePresetFolderName(_ base: String) -> String {
        let reserved = NSLocalizedString("theme.preset.default", comment: "")
        var candidate = base
        var index = 2
        while preset(named: candidate) != nil
            || FileManager.default.fileExists(atPath: presetDirectoryURL(for: candidate).path)
            || candidate.localizedCaseInsensitiveCompare(reserved) == .orderedSame {
            candidate = "\(base) \(index)"
            index += 1
        }
        return candidate
    }

    /// 按显示名查找预设（不区分大小写），包含内置默认主题。
    func preset(named rawName: String) -> ThemePreset? {
        guard let name = Self.sanitizedPresetName(rawName) else { return nil }
        return presets.first {
            $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
        }
    }

    /// 给「保存主题」建议一个未被占用的名称。
    func suggestedPresetName() -> String {
        let base = NSLocalizedString("theme.preset.newName", comment: "")
        return uniquePresetFolderName(base)
    }

    /// 把当前主题保存到偏好目录的 Themes/<名称>/ 文件夹。
    @discardableResult
    func saveCurrentAsPreset(named rawName: String, overwrite: Bool = false) throws -> ThemePreset {
        guard let name = Self.sanitizedPresetName(rawName) else {
            throw ThemeStoreError.invalidName
        }
        if name.localizedCaseInsensitiveCompare(NSLocalizedString("theme.preset.default", comment: "")) == .orderedSame {
            throw ThemeStoreError.reservedName
        }
        let existing = preset(named: name)
        if let existing {
            if existing.isBuiltin { throw ThemeStoreError.reservedName }
            if !overwrite { throw ThemeStoreError.nameExists(existing.name) }
        }
        // 覆盖时沿用已有的文件夹名，避免大小写不敏感文件系统上出现重复主题。
        let folderName = existing?.id ?? name
        let folder = presetDirectoryURL(for: folderName)
        if existing == nil, FileManager.default.fileExists(atPath: folder.path), !overwrite {
            throw ThemeStoreError.nameExists(name)
        }
        let fm = FileManager.default
        var presetConfig = theme.normalized()
        var copiedFileName: String?
        var obsoleteCurrentBackground: URL?
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            if let imageURL = backgroundImageURL {
                let fileName = imageURL.lastPathComponent
                let destination = folder
                    .appendingPathComponent("Backgrounds", isDirectory: true)
                    .appendingPathComponent(fileName)
                try fm.createDirectory(
                    at: destination.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if imageURL.standardizedFileURL != destination.standardizedFileURL {
                    if fm.fileExists(atPath: destination.path) {
                        try fm.removeItem(at: destination)
                    }
                    try fm.copyItem(at: imageURL, to: destination)
                    if imageURL.deletingLastPathComponent().standardizedFileURL
                        == currentBackgroundsDirectory.standardizedFileURL {
                        obsoleteCurrentBackground = imageURL
                    }
                }
                presetConfig.window.backgroundImage = "Backgrounds/\(fileName)"
                copiedFileName = fileName
                cleanUnusedBackgrounds(in: folder, keeping: fileName)
            } else {
                presetConfig.window.backgroundImage = nil
            }
            try Self.writeYAML(presetConfig, to: folder.appendingPathComponent(Self.themeFileName))
            let infoURL = folder.appendingPathComponent(Self.infoFileName)
            if let infoText = try? String(contentsOf: infoURL, encoding: .utf8),
               var info = try? YAMLDecoder().decode(ThemePackageInfo.self, from: infoText) {
                info.name = folderName
                try Self.writePackageInfo(info.normalized(), to: infoURL)
            }
        } catch {
            throw ThemeStoreError.unableToWrite(error.localizedDescription)
        }
        if let obsoleteCurrentBackground {
            try? fm.removeItem(at: obsoleteCurrentBackground)
        }
        refreshPresets()
        setSelectedPresetID(folderName)
        if let copiedFileName {
            // 当前主题改为直接引用刚保存的预设文件夹，不再保留额外副本。
            let activeRelative = "Themes/\(folderName)/Backgrounds/\(copiedFileName)"
            if theme.window.backgroundImage != activeRelative {
                var next = theme
                next.window.backgroundImage = activeRelative
                theme = next
                scheduleSave()
            }
        }
        return presets.first(where: { $0.id == folderName })
            ?? ThemePreset(id: folderName, name: folderName, theme: theme)
    }

    /// 重命名用户主题时会同步重命名偏好目录里的主题文件夹。
    func renamePreset(id: String, to rawName: String) throws {
        guard id != ThemePreset.builtinID else { throw ThemeStoreError.builtinReadOnly }
        guard let entry = presets.first(where: { $0.id == id }) else { return }
        guard let name = Self.sanitizedPresetName(rawName) else {
            throw ThemeStoreError.invalidName
        }
        if name.localizedCaseInsensitiveCompare(NSLocalizedString("theme.preset.default", comment: "")) == .orderedSame {
            throw ThemeStoreError.reservedName
        }
        let source = themesDirectory.appendingPathComponent(entry.id)
        let destination = presetDirectoryURL(for: name)
        if source.path == destination.path { return }
        if let existing = preset(named: name), existing.id != id {
            throw ThemeStoreError.nameExists(name)
        }
        if FileManager.default.fileExists(atPath: destination.path),
           preset(named: name) == nil {
            throw ThemeStoreError.nameExists(name)
        }
        do {
            try FileManager.default.moveItem(at: source, to: destination)
        } catch {
            throw ThemeStoreError.unableToWrite(error.localizedDescription)
        }
        let infoURL = destination.appendingPathComponent(Self.infoFileName)
        if let infoText = try? String(contentsOf: infoURL, encoding: .utf8),
           var info = try? YAMLDecoder().decode(ThemePackageInfo.self, from: infoText) {
            info.name = name
            try? Self.writePackageInfo(info.normalized(), to: infoURL)
        }
        let oldPrefix = "Themes/\(entry.id)/"
        let newPrefix = "Themes/\(name)/"
        if let relative = theme.window.backgroundImage, relative.hasPrefix(oldPrefix) {
            var next = theme
            next.window.backgroundImage = newPrefix + String(relative.dropFirst(oldPrefix.count))
            theme = next
            scheduleSave()
        }
        let previousID = selectedPresetID
        refreshPresets()
        if previousID == entry.id {
            setSelectedPresetID(name)
        }
    }

    /// 删除用户主题。只删除预设文件夹，不影响当前外观与 theme.yml。
    func deletePreset(id: String) throws {
        guard id != ThemePreset.builtinID else { throw ThemeStoreError.builtinReadOnly }
        guard let entry = presets.first(where: { $0.id == id }) else { return }
        let url = presetDirectoryURL(for: entry.id).standardizedFileURL
        let base = themesDirectory.standardizedFileURL.path + "/"
        guard url.path.hasPrefix(base) else { throw ThemeStoreError.unableToWrite(entry.id) }
        // 当前主题若正直接引用该预设的背景图，先搬到 Current，删除预设后外观不变。
        let folderPrefix = "Themes/\(entry.id)/"
        if let relative = theme.window.backgroundImage, relative.hasPrefix(folderPrefix) {
            let fm = FileManager.default
            let source = safeRelativeURL(relative, under: preferencesDirectory)
            let fileName = source?.lastPathComponent
                ?? URL(fileURLWithPath: relative).lastPathComponent
            let destination = currentBackgroundsDirectory.appendingPathComponent(fileName)
            if let source, fm.fileExists(atPath: source.path) {
                try? fm.createDirectory(
                    at: currentBackgroundsDirectory,
                    withIntermediateDirectories: true
                )
                if source.standardizedFileURL != destination.standardizedFileURL {
                    if fm.fileExists(atPath: destination.path) {
                        try? fm.removeItem(at: destination)
                    }
                    try? fm.copyItem(at: source, to: destination)
                }
            }
            var next = theme
            next.window.backgroundImage = "Current/Backgrounds/\(fileName)"
            theme = next
            scheduleSave()
        }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            throw ThemeStoreError.unableToWrite(error.localizedDescription)
        }
        let previousID = selectedPresetID
        refreshPresets()
        if previousID == entry.id {
            setSelectedPresetID(resolvedPresetID(for: theme, storedID: nil))
        }
    }

    private func cleanUnusedBackgrounds(in folder: URL, keeping fileName: String) {
        let backgrounds = folder.appendingPathComponent("Backgrounds", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: backgrounds,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return }
        for file in files where file.lastPathComponent != fileName {
            try? FileManager.default.removeItem(at: file)
        }
    }

    // MARK: - 主题附加信息

    /// 读取预设的 info.yml；没有时返回仅含名称的空信息。
    func packageInfo(forPresetID id: String) -> ThemePackageInfo? {
        if id == ThemePreset.builtinID {
            let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
            return ThemePackageInfo(
                formatVersion: 1,
                name: NSLocalizedString("theme.preset.default", comment: ""),
                author: "RunProcess",
                version: appVersion,
                description: nil,
                homepage: "https://github.com/CaoHaoran-Dev/RunProcess",
                license: "MIT"
            )
        }
        guard let entry = preset(withID: id) else { return nil }
        let infoURL = presetDirectoryURL(for: entry.id).appendingPathComponent(Self.infoFileName)
        if let text = try? String(contentsOf: infoURL, encoding: .utf8),
           var info = try? YAMLDecoder().decode(ThemePackageInfo.self, from: text) {
            info = info.normalized()
            info.name = entry.name
            return info
        }
        return ThemePackageInfo(formatVersion: 1, name: entry.name)
    }

    /// 保存用户预设的附加信息到其 info.yml。
    func updatePackageInfo(forPresetID id: String, _ info: ThemePackageInfo) throws {
        guard id != ThemePreset.builtinID else { throw ThemeStoreError.builtinReadOnly }
        guard let entry = preset(withID: id) else { return }
        var next = info.normalized()
        next.name = entry.name
        let infoURL = presetDirectoryURL(for: entry.id).appendingPathComponent(Self.infoFileName)
        do {
            try Self.writePackageInfo(next, to: infoURL)
        } catch {
            throw ThemeStoreError.unableToWrite(error.localizedDescription)
        }
    }

    // MARK: - 导入 / 导出

    /// 导入主题：`.rtp` 按主题包处理，其余按旧版 YAML 主题处理。
    /// 返回非 nil 表示有需要告知用户的提示（例如背景图缺失）。
    @discardableResult
    func importTheme(from url: URL) throws -> String? {
        if url.pathExtension.lowercased() == "rtp" {
            return try importThemePackage(from: url)
        }
        return try importLegacyTheme(from: url)
    }

    private func importThemePackage(from url: URL) throws -> String? {
        let fm = FileManager.default
        let tempRoot = try makeTemporaryDirectory()
        defer { try? fm.removeItem(at: tempRoot) }
        do {
            try Self.runDitto(["-x", "-k", url.path, tempRoot.path])
        } catch {
            throw ThemeStoreError.archiveFailed(error.localizedDescription)
        }

        var root = tempRoot
        if !fm.fileExists(atPath: root.appendingPathComponent(Self.themeFileName).path) {
            let children = (try? fm.contentsOfDirectory(
                at: tempRoot,
                includingPropertiesForKeys: nil
            )) ?? []
            let candidates = children.filter {
                fm.fileExists(atPath: $0.appendingPathComponent(Self.themeFileName).path)
            }
            guard candidates.count == 1, let first = candidates.first else {
                throw ThemeStoreError.invalidPackage
            }
            root = first
        }
        guard !containsSymbolicLinks(root) else { throw ThemeStoreError.invalidPackage }

        let themeURL = root.appendingPathComponent(Self.themeFileName)
        guard let text = try? String(contentsOf: themeURL, encoding: .utf8) else {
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
        guard imported.version <= 1 else { throw ThemeStoreError.unsupportedVersion(imported.version) }
        imported = imported.normalized()

        var info: ThemePackageInfo?
        let infoURL = root.appendingPathComponent(Self.infoFileName)
        if let infoText = try? String(contentsOf: infoURL, encoding: .utf8),
           let decoded = try? YAMLDecoder().decode(ThemePackageInfo.self, from: infoText) {
            info = decoded.normalized()
        }

        let baseName = Self.sanitizedPresetName(info?.name ?? root.lastPathComponent)
            ?? NSLocalizedString("theme.preset.newName", comment: "")
        let name = uniquePresetFolderName(baseName)
        let folder = presetDirectoryURL(for: name)
        var warning: String?
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            if let rawImage = imported.window.backgroundImage, !rawImage.isEmpty {
                if let source = safeRelativeURL(rawImage, under: root),
                   fm.fileExists(atPath: source.path),
                   let copiedName = try? copyBackgroundImageIntoPresetFolder(source, folder: folder) {
                    imported.window.backgroundImage = "Backgrounds/\(copiedName)"
                } else {
                    imported.window.backgroundImage = nil
                    warning = NSLocalizedString("theme.import.missingImage", comment: "")
                }
            }
            try Self.writeYAML(imported, to: folder.appendingPathComponent(Self.themeFileName))
            if info != nil {
                var savedInfo = info ?? ThemePackageInfo()
                savedInfo.name = name
                try Self.writePackageInfo(
                    savedInfo.normalized(),
                    to: folder.appendingPathComponent(Self.infoFileName)
                )
            }
        } catch {
            try? fm.removeItem(at: folder)
            throw error as? ThemeStoreError ?? ThemeStoreError.unableToWrite(error.localizedDescription)
        }
        refreshPresets()
        applyPreset(id: name)
        return warning
    }

    private func importLegacyTheme(from url: URL) throws -> String? {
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

        let fm = FileManager.default
        let baseName = Self.sanitizedPresetName(url.deletingPathExtension().lastPathComponent)
            ?? NSLocalizedString("theme.preset.newName", comment: "")
        let name = uniquePresetFolderName(baseName)
        let folder = presetDirectoryURL(for: name)
        var warning: String?
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            if let rawImage = imported.window.backgroundImage, !rawImage.isEmpty {
                let sourceDir = url.deletingLastPathComponent()
                let candidates = [
                    sourceDir.appendingPathComponent(rawImage),
                    preferencesDirectory.appendingPathComponent(rawImage)
                ]
                if let source = candidates.first(where: { fm.fileExists(atPath: $0.path) }),
                   let copiedName = try? copyBackgroundImageIntoPresetFolder(source, folder: folder) {
                    imported.window.backgroundImage = "Backgrounds/\(copiedName)"
                } else {
                    imported.window.backgroundImage = nil
                    warning = NSLocalizedString("theme.import.missingImage", comment: "")
                }
            }
            try Self.writeYAML(imported, to: folder.appendingPathComponent(Self.themeFileName))
        } catch {
            try? fm.removeItem(at: folder)
            throw error as? ThemeStoreError ?? ThemeStoreError.unableToWrite(error.localizedDescription)
        }

        refreshPresets()
        applyPreset(id: name)
        return warning
    }

    /// 导出主题为 `.rtp`（压缩的主题文件夹）。`presetID` 为 nil 时导出当前主题。
    func exportTheme(presetID: String?,
                     to url: URL,
                     includeInfo: Bool,
                     info: ThemePackageInfo? = nil) throws {
        let fm = FileManager.default
        let target: ThemePreset?
        let config: ThemeConfig
        let backgroundSource: URL?
        let storedInfo: ThemePackageInfo?

        if let presetID {
            guard let entry = presets.first(where: { $0.id == presetID }),
                  let entryTheme = entry.theme else {
                throw ThemeStoreError.invalidPackage
            }
            target = entry
            config = entryTheme.normalized()
            backgroundSource = entry.isBuiltin ? nil : backgroundImageURL(for: entry)
            storedInfo = packageInfo(forPresetID: entry.id)
        } else {
            target = currentPreset()
            config = theme.normalized()
            backgroundSource = backgroundImageURL
            if let current = target, !current.isBuiltin {
                storedInfo = packageInfo(forPresetID: current.id)
            } else {
                storedInfo = nil
            }
        }

        let exportName = target?.name ?? NSLocalizedString("theme.preset.unsaved", comment: "")
        let folderName = Self.sanitizedPresetName(exportName) ?? "Theme"
        let tempRoot = try makeTemporaryDirectory()
        defer { try? fm.removeItem(at: tempRoot) }
        let staging = tempRoot.appendingPathComponent(folderName, isDirectory: true)
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            var exported = config
            if let backgroundSource {
                let fileName = backgroundSource.lastPathComponent
                let destination = staging
                    .appendingPathComponent("Backgrounds", isDirectory: true)
                    .appendingPathComponent(fileName)
                try fm.createDirectory(at: destination.deletingLastPathComponent(),
                                       withIntermediateDirectories: true)
                try fm.copyItem(at: backgroundSource, to: destination)
                exported.window.backgroundImage = "Backgrounds/\(fileName)"
            } else {
                exported.window.backgroundImage = nil
            }
            try Self.writeYAML(exported, to: staging.appendingPathComponent(Self.themeFileName))
            if includeInfo {
                var infoToWrite = (info ?? storedInfo ?? ThemePackageInfo()).normalized()
                infoToWrite.formatVersion = 1
                infoToWrite.name = exportName
                try Self.writePackageInfo(
                    infoToWrite,
                    to: staging.appendingPathComponent(Self.infoFileName)
                )
            }
            let zipURL = tempRoot.appendingPathComponent(UUID().uuidString + ".zip")
            try Self.runDitto([
                "-c", "-k", "--sequesterRsrc", "--keepParent", staging.path, zipURL.path
            ])
            let destination = url.pathExtension.lowercased() == "rtp"
                ? url
                : url.appendingPathExtension("rtp")
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try fm.copyItem(at: zipURL, to: destination)
        } catch {
            if let error = error as? ThemeStoreError { throw error }
            throw ThemeStoreError.unableToWrite(error.localizedDescription)
        }
    }

    // MARK: - 背景图

    var backgroundImageURL: URL? {
        backgroundImageURL(for: theme)
    }

    /// 解析任意主题配置引用的背景图（相对 Preferences 目录）。
    func backgroundImageURL(for config: ThemeConfig) -> URL? {
        backgroundImageURL(for: config, in: preferencesDirectory)
    }

    /// 解析预设引用的背景图（相对该预设在 Themes 下的文件夹）。
    func backgroundImageURL(for preset: ThemePreset) -> URL? {
        guard let config = preset.theme else { return nil }
        if preset.isBuiltin { return backgroundImageURL(for: config) }
        return backgroundImageURL(for: config, in: presetDirectoryURL(for: preset.id))
    }

    private func backgroundImageURL(for config: ThemeConfig, in base: URL) -> URL? {
        guard let relative = config.window.backgroundImage, !relative.isEmpty else { return nil }
        guard let url = safeRelativeURL(relative, under: base),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    private func safeRelativeURL(_ relative: String, under base: URL) -> URL? {
        guard !relative.isEmpty else { return nil }
        let baseURL = base.standardizedFileURL
        let url = baseURL.appendingPathComponent(relative).standardizedFileURL
        guard url.path.hasPrefix(baseURL.path + "/") else { return nil }
        return url
    }

    private func copyBackgroundImageIntoPresetFolder(_ source: URL, folder: URL) throws -> String {
        let backgrounds = folder.appendingPathComponent("Backgrounds", isDirectory: true)
        try FileManager.default.createDirectory(at: backgrounds, withIntermediateDirectories: true)
        let ext = source.pathExtension.isEmpty ? "png" : source.pathExtension
        let fileName = UUID().uuidString + "." + ext
        try FileManager.default.copyItem(at: source, to: backgrounds.appendingPathComponent(fileName))
        return fileName
    }

    /// 选择一张新背景图：复制进当前主题的 Current/Backgrounds，原图被移动/删除也不受影响。
    func setBackgroundImage(from url: URL) throws {
        guard let copied = try? copyBackgroundImageToStore(from: url) else {
            throw ThemeStoreError.unableToWrite(url.lastPathComponent)
        }
        update { config in
            config.window.backgroundImage = "Current/Backgrounds/\(copied.lastPathComponent)"
            if config.window.backgroundImageOpacity <= 0.01 {
                config.window.backgroundImageOpacity = 0.35
            }
        }
    }

    func clearBackgroundImage() {
        update { $0.window.backgroundImage = nil }
    }

    private func copyBackgroundImageToStore(from url: URL) throws -> URL {
        try FileManager.default.createDirectory(
            at: currentBackgroundsDirectory,
            withIntermediateDirectories: true
        )
        let ext = url.pathExtension.isEmpty ? "png" : url.pathExtension
        let dest = currentBackgroundsDirectory
            .appendingPathComponent(UUID().uuidString + "." + ext)
        try FileManager.default.copyItem(at: url, to: dest)
        return dest
    }

    // MARK: - 主题包工具

    private static let packageInfoHeader = """
    # RunProcess Theme Package Info
    #
    # Optional metadata stored as info.yml inside a theme folder or .rtp package.

    """

    private static func writePackageInfo(_ info: ThemePackageInfo, to url: URL) throws {
        let encoder = YAMLEncoder()
        encoder.options.indent = 2
        let yaml = try encoder.encode(info.normalized())
        try (packageInfoHeader + yaml).write(to: url, atomically: true, encoding: .utf8)
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("RunProcessTheme-\\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// 用系统 `ditto` 处理 zip 格式的 `.rtp` 主题包。
    private static func runDitto(_ arguments: [String]) throws {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        task.arguments = arguments
        let errorPipe = Pipe()
        let outputPipe = Pipe()
        task.standardError = errorPipe
        task.standardOutput = outputPipe
        do {
            try task.run()
        } catch {
            throw ThemeStoreError.archiveFailed(error.localizedDescription)
        }
        task.waitUntilExit()
        guard task.terminationStatus == 0 else {
            let data = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let message = String(decoding: data, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw ThemeStoreError.archiveFailed(message)
        }
    }

    private func containsSymbolicLinks(_ root: URL) -> Bool {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: []
        ) else { return false }
        for case let url as URL in enumerator {
            if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
                return true
            }
        }
        return false
    }
}
