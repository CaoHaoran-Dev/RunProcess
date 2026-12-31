//
//  ThemeTests.swift
//  RunProcessTests
//
//  外观 › 个性化主题的 YAML 读写、迁移与配色解析。
//

import XCTest
import AppKit
import SwiftUI

#if BETA
@testable import RunProcess_Preview
#else
@testable import RunProcess
#endif

@MainActor
final class ThemeStoreTests: XCTestCase {

    private var tempDirectory: URL!

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("RunProcessThemeTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDirectory {
            try? FileManager.default.removeItem(at: tempDirectory)
        }
    }

    private func legacy(material: AppearanceStyle = .frostedGlass,
                        enabled: Bool = true,
                        scheme: AppSettings.OutputColorScheme = .auto) -> LegacyThemeSnapshot {
        LegacyThemeSnapshot(appearanceStyle: material,
                            outputColorsEnabled: enabled,
                            outputColorScheme: scheme)
    }

    // MARK: - 默认与迁移

    func testFirstLaunchMigratesLegacyAppearance() {
        let store = ThemeStore(preferencesDirectory: tempDirectory,
                               legacy: legacy(material: .none, enabled: false, scheme: .dark))

        XCTAssertEqual(store.theme.window.material, .none)
        XCTAssertFalse(store.theme.ansi.enabled)
        XCTAssertEqual(store.theme.ansi.scheme, .dark)
        XCTAssertEqual(store.theme.text.input.size, 18)
        XCTAssertEqual(store.theme.text.output.size, 13)
        XCTAssertEqual(store.theme.text.terminal.size, 13)
        XCTAssertEqual(store.theme.layout.density, .standard)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.themeFileURL.path))
        XCTAssertNil(store.loadWarning)
    }

    func testYAMLRoundTrip() {
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        var config = store.theme
        config.text.input.size = 22
        config.text.input.font = "Menlo"
        config.text.output.size = 16
        config.text.output.color = "#ABCDEF"
        config.text.terminal.size = 15
        config.window.material = .frostedGlass
        config.window.accent = "#123456"
        config.window.backgroundImageOpacity = 0.55
        config.ansi.enabled = true
        config.ansi.scheme = .dark
        config.ansi.light.normal[1] = "#010203"
        config.ansi.dark.bright[2] = "#AABBCC"
        config.layout.density = .custom
        config.layout.horizontalPadding = 26
        store.setTheme(config)
        store.flush()

        let reloaded = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        XCTAssertEqual(reloaded.theme, config.normalized())
        XCTAssertNil(reloaded.loadWarning)

        let yaml = try! String(contentsOf: store.themeFileURL, encoding: .utf8)
        XCTAssertTrue(yaml.contains("size: 22"))
        XCTAssertTrue(yaml.contains("backgroundImageOpacity: 0.55"))
        XCTAssertFalse(yaml.contains("e+1"))
    }

    func testNormalizationClampsAndFallsBack() {
        var config = ThemeConfig.builtinDefault
        config.text.input.size = 999
        config.text.output.size = 1
        config.text.terminal.size = 5
        config.window.backgroundImageOpacity = 5
        config.window.accent = "not-a-color"
        config.text.input.color = "#12"
        config.ansi.light.normal = ["#FFFFFF"]
        config.layout.density = .custom
        config.layout.horizontalPadding = 1000

        let normalized = config.normalized()
        XCTAssertEqual(normalized.text.input.size, 32)
        XCTAssertEqual(normalized.text.output.size, 10)
        XCTAssertEqual(normalized.text.terminal.size, 10)
        XCTAssertEqual(normalized.window.backgroundImageOpacity, 1)
        XCTAssertNil(normalized.window.accent)
        XCTAssertNil(normalized.text.input.color)
        XCTAssertEqual(normalized.ansi.light.normal, ANSIPalette.systemLight.normal)
        XCTAssertEqual(normalized.layout.horizontalPadding, 32)
    }

    func testInvalidYAMLKeepsBackupAndFallsBack() throws {
        let themeURL = tempDirectory.appendingPathComponent("theme.yml")
        try "not: [valid".write(to: themeURL, atomically: true, encoding: .utf8)

        let store = ThemeStore(preferencesDirectory: tempDirectory,
                               legacy: legacy(material: .frostedGlass, enabled: false, scheme: .light))
        XCTAssertNotNil(store.loadWarning)
        XCTAssertEqual(store.theme.window.material, .frostedGlass)
        XCTAssertFalse(store.theme.ansi.enabled)
        XCTAssertEqual(store.theme.ansi.scheme, .light)

        let files = try FileManager.default.contentsOfDirectory(atPath: tempDirectory.path)
        XCTAssertTrue(files.contains { $0.hasPrefix("theme.invalid-") })
        XCTAssertTrue(FileManager.default.fileExists(atPath: themeURL.path))
    }

    func testNewerVersionIsRejected() throws {
        let themeURL = tempDirectory.appendingPathComponent("theme.yml")
        try "version: 99\n".write(to: themeURL, atomically: true, encoding: .utf8)

        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        XCTAssertNotNil(store.loadWarning)
        XCTAssertFalse(store.reloadFromDisk())
    }

    // MARK: - 预设 / 导入导出

    func testExportImportPreset() throws {
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        var config = store.theme
        config.text.output.size = 19
        config.window.accent = "#987654"
        config.layout.density = .compact
        store.setTheme(config)
        let saved = try store.saveCurrentAsPreset(named: "MyTheme")
        store.flush()

        let exportURL = tempDirectory.appendingPathComponent("MyTheme.rtp")
        try store.exportTheme(
            presetID: saved.id,
            to: exportURL,
            includeInfo: true,
            info: ThemePackageInfo(author: "Tester", version: "1.2", description: "A test theme")
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: exportURL.path))

        let otherDir = tempDirectory.appendingPathComponent("other", isDirectory: true)
        let other = ThemeStore(preferencesDirectory: otherDir, legacy: legacy())
        let warning = try other.importTheme(from: exportURL)
        XCTAssertNil(warning)
        XCTAssertEqual(other.theme.text.output.size, 19)
        XCTAssertEqual(other.theme.window.accent, "#987654")
        XCTAssertEqual(other.theme.layout.density, .compact)

        XCTAssertTrue(other.presets.contains { $0.id == "MyTheme" })
        XCTAssertEqual(other.currentPresetID(), "MyTheme")
        XCTAssertEqual(other.packageInfo(forPresetID: "MyTheme")?.author, "Tester")
        XCTAssertEqual(other.packageInfo(forPresetID: "MyTheme")?.version, "1.2")
        XCTAssertEqual(
            other.packageInfo(forPresetID: "MyTheme")?.description,
            "A test theme"
        )

        other.update { $0.text.output.size = 20 }
        XCTAssertEqual(other.currentPresetID(), "custom")

        other.applyPreset(id: "MyTheme")
        XCTAssertEqual(other.theme.text.output.size, 19)
    }

    func testImportRejectsInvalidFile() throws {
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        let url = tempDirectory.appendingPathComponent("broken.yml")
        try "nonsense: true".write(to: url, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try store.importTheme(from: url))
    }

    func testImportWithMissingBackgroundImageWarns() throws {
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        let url = tempDirectory.appendingPathComponent("WithImage.yml")
        try "version: 1\nwindow:\n  backgroundImage: Backgrounds/missing.png\n"
            .write(to: url, atomically: true, encoding: .utf8)
        let warning = try store.importTheme(from: url)
        XCTAssertNotNil(warning)
        XCTAssertNil(store.theme.window.backgroundImage)
    }

    func testSaveCurrentThemeCreatesUserPresetAndReloads() throws {
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        store.update { config in
            config.window.accent = "#112233"
            config.text.output.size = 17
        }
        XCTAssertEqual(store.presets.count, 1)
        XCTAssertNil(store.currentPreset())

        let saved = try store.saveCurrentAsPreset(named: "我的主题")
        XCTAssertEqual(saved.name, "我的主题")
        XCTAssertEqual(saved.id, "我的主题")
        XCTAssertEqual(store.currentPresetID(), "我的主题")
        XCTAssertEqual(store.currentPreset()?.name, "我的主题")
        let fileURL = store.themesDirectory
            .appendingPathComponent("我的主题")
            .appendingPathComponent("theme.yml")
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))

        let reloaded = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        XCTAssertEqual(reloaded.presets.count, 2)
        XCTAssertEqual(reloaded.presets.last?.name, "我的主题")
        XCTAssertEqual(reloaded.presets.last?.theme?.window.accent, "#112233")
        XCTAssertEqual(reloaded.presets.last?.theme?.text.output.size, 17)
        XCTAssertTrue(reloaded.presets.first?.isBuiltin ?? false)
    }

    func testSaveRejectsDuplicateWithoutOverwriteAndReservedNames() throws {
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        try store.saveCurrentAsPreset(named: "Work")
        store.update { $0.window.accent = "#ABCDEF" }

        XCTAssertThrowsError(try store.saveCurrentAsPreset(named: "work")) { error in
            guard case ThemeStoreError.nameExists = error else {
                return XCTFail("Expected nameExists, got \(error)")
            }
        }
        XCTAssertThrowsError(try store.saveCurrentAsPreset(named: "   ")) { error in
            guard case ThemeStoreError.invalidName = error else {
                return XCTFail("Expected invalidName, got \(error)")
            }
        }
        XCTAssertThrowsError(try store.saveCurrentAsPreset(named: ThemePreset.builtinID)) { error in
            guard case ThemeStoreError.invalidName = error else {
                return XCTFail("Expected invalidName for reserved id, got \(error)")
            }
        }

        try store.saveCurrentAsPreset(named: "Work", overwrite: true)
        let reloaded = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        let preset = try XCTUnwrap(reloaded.preset(named: "Work"))
        XCTAssertEqual(preset.theme?.window.accent, "#ABCDEF")
        XCTAssertEqual(reloaded.presets.filter { !$0.isBuiltin }.count, 1)
    }

    func testRenameAndDeleteUserPresetKeepsCurrentTheme() throws {
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        store.update { $0.window.accent = "#445566" }
        try store.saveCurrentAsPreset(named: "Old")

        XCTAssertThrowsError(try store.renamePreset(id: ThemePreset.builtinID, to: "Changed")) { error in
            guard case ThemeStoreError.builtinReadOnly = error else {
                return XCTFail("Expected builtinReadOnly, got \(error)")
            }
        }
        XCTAssertThrowsError(try store.deletePreset(id: ThemePreset.builtinID)) { error in
            guard case ThemeStoreError.builtinReadOnly = error else {
                return XCTFail("Expected builtinReadOnly, got \(error)")
            }
        }

        try store.renamePreset(id: "Old", to: "New Name")
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: store.themesDirectory.appendingPathComponent("Old").path))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: store.themesDirectory.appendingPathComponent("New Name").path))
        XCTAssertEqual(store.currentPresetID(), "New Name")
        XCTAssertEqual(store.currentPreset()?.name, "New Name")

        try store.deletePreset(id: "New Name")
        XCTAssertEqual(store.presets.count, 1)
        XCTAssertTrue(store.presets[0].isBuiltin)
        XCTAssertNil(store.currentPreset())
        XCTAssertEqual(store.currentPresetID(), "custom")
        XCTAssertEqual(store.theme.window.accent, "#445566")
    }

    func testImportingSameNameTwiceCreatesTwoPresets() throws {
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        let sourceURL = tempDirectory.appendingPathComponent("Dup.yml")
        try "version: 1\ntext:\n  output:\n    size: 15\n"
            .write(to: sourceURL, atomically: true, encoding: .utf8)

        try store.importTheme(from: sourceURL)
        try store.importTheme(from: sourceURL)

        let names = store.presets.filter { !$0.isBuiltin }.map(\.name)
        XCTAssertEqual(names.count, 2)
        XCTAssertEqual(Set(names), Set(["Dup", "Dup 2"]))
        XCTAssertEqual(store.currentPresetID(), "Dup 2")
    }

    func testSanitizedPresetNameRemovesPathSeparators() {
        XCTAssertEqual(ThemeStore.sanitizedPresetName("  Neon / Blue  "), "Neon  Blue")
        XCTAssertNil(ThemeStore.sanitizedPresetName("   "))
        XCTAssertNil(ThemeStore.sanitizedPresetName("..."))
        XCTAssertNil(ThemeStore.sanitizedPresetName(ThemePreset.builtinID))
    }

    func testSavedThemeMatchingDefaultIsPreferredOverBuiltin() throws {
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        try store.saveCurrentAsPreset(named: "Mine")

        XCTAssertEqual(store.currentPresetID(), "Mine")
        XCTAssertEqual(store.currentPreset()?.name, "Mine")
    }

    @MainActor
    func testSwitchingBetweenPresetsWithIdenticalContentUpdatesSelection() throws {
        // 让初始主题与 builtinDefault 内容完全一致，复现“两个预设内容相同”的场景。
        let snapshot = legacy(material: AppSettings.defaultAppearanceStyle)
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: snapshot)
        XCTAssertEqual(store.theme, ThemeConfig.builtinDefault)
        try store.saveCurrentAsPreset(named: "Mine")
        XCTAssertEqual(store.currentPresetID(), "Mine")

        // 内容与默认主题完全相同，但点击默认预设仍应切换当前预设。
        store.applyPreset(id: ThemePreset.builtinID)
        XCTAssertEqual(store.theme, ThemeConfig.builtinDefault)
        XCTAssertEqual(store.currentPresetID(), ThemePreset.builtinID)
        XCTAssertTrue(store.currentPreset()?.isBuiltin ?? false)

        // 选择会被持久化，重新加载后不会退回同名内容的其他预设。
        let reloaded = ThemeStore(preferencesDirectory: tempDirectory, legacy: snapshot)
        XCTAssertEqual(reloaded.currentPresetID(), ThemePreset.builtinID)
        reloaded.applyPreset(id: "Mine")
        XCTAssertEqual(reloaded.currentPresetID(), "Mine")

        let reloadedAgain = ThemeStore(preferencesDirectory: tempDirectory, legacy: snapshot)
        XCTAssertEqual(reloadedAgain.currentPresetID(), "Mine")
    }

    func testThemePackageContainsBackgroundAndOptionalInfo() throws {
        let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        let sourceURL = tempDirectory.appendingPathComponent("bg.png")
        try Data(base64Encoded: pngBase64)!.write(to: sourceURL)

        let sourceDir = tempDirectory.appendingPathComponent("source", isDirectory: true)
        let store = ThemeStore(preferencesDirectory: sourceDir, legacy: legacy())
        try store.setBackgroundImage(from: sourceURL)
        store.update { $0.window.accent = "#112233" }
        let saved = try store.saveCurrentAsPreset(named: "With Background")
        store.flush()

        let presetFolder = store.presetDirectoryURL(for: saved.id)
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: presetFolder.appendingPathComponent("theme.yml").path))
        let relative = try XCTUnwrap(
            store.presets.first { $0.id == saved.id }?.theme?.window.backgroundImage)
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: presetFolder.appendingPathComponent(relative).path))
        let activeBackground = try XCTUnwrap(store.backgroundImageURL)
        XCTAssertEqual(
            activeBackground.standardizedFileURL.path,
            presetFolder.appendingPathComponent(relative).standardizedFileURL.path
        )
        XCTAssertEqual(store.theme.window.backgroundImage, "Themes/\(saved.id)/\(relative)")
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: store.preferencesDirectory.appendingPathComponent("Backgrounds").path))
        let leftoverCurrent = try FileManager.default.contentsOfDirectory(
            atPath: store.currentBackgroundsDirectory.path
        )
        XCTAssertTrue(leftoverCurrent.isEmpty)

        let withInfoURL = tempDirectory.appendingPathComponent("WithInfo.rtp")
        try store.exportTheme(
            presetID: saved.id,
            to: withInfoURL,
            includeInfo: true,
            info: ThemePackageInfo(author: "Alice", homepage: "https://example.com")
        )
        XCTAssertEqual(withInfoURL.pathExtension, "rtp")

        let targetOne = ThemeStore(
            preferencesDirectory: tempDirectory.appendingPathComponent("target1", isDirectory: true),
            legacy: legacy()
        )
        XCTAssertNil(try targetOne.importTheme(from: withInfoURL))
        XCTAssertEqual(targetOne.currentPresetID(), "With Background")
        let importedPreset = try XCTUnwrap(targetOne.presets.first { !$0.isBuiltin })
        let importedPresetBackground = try XCTUnwrap(targetOne.backgroundImageURL(for: importedPreset))
        let importedActiveBackground = try XCTUnwrap(targetOne.backgroundImageURL)
        XCTAssertEqual(
            importedPresetBackground.standardizedFileURL.path,
            importedActiveBackground.standardizedFileURL.path
        )
        XCTAssertTrue(importedActiveBackground.path.contains("/Themes/\(importedPreset.id)/Backgrounds/"))
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: targetOne.preferencesDirectory.appendingPathComponent("Backgrounds").path))
        XCTAssertEqual(
            targetOne.packageInfo(forPresetID: importedPreset.id)?.author,
            "Alice"
        )
        XCTAssertEqual(
            targetOne.packageInfo(forPresetID: importedPreset.id)?.homepage,
            "https://example.com"
        )

        let withoutInfoURL = tempDirectory.appendingPathComponent("WithoutInfo.rtp")
        try store.exportTheme(
            presetID: saved.id,
            to: withoutInfoURL,
            includeInfo: false,
            info: ThemePackageInfo(author: "Bob")
        )
        let targetTwo = ThemeStore(
            preferencesDirectory: tempDirectory.appendingPathComponent("target2", isDirectory: true),
            legacy: legacy()
        )
        XCTAssertNil(try targetTwo.importTheme(from: withoutInfoURL))
        let importedWithoutInfo = try XCTUnwrap(targetTwo.presets.first { !$0.isBuiltin })
        XCTAssertNil(targetTwo.packageInfo(forPresetID: importedWithoutInfo.id)?.author)
        XCTAssertNil(targetTwo.packageInfo(forPresetID: importedWithoutInfo.id)?.homepage)
    }

    func testLegacyPresetFileMigratesToFolderWithBackground() throws {
        let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        let legacyBackgrounds = store.preferencesDirectory
            .appendingPathComponent("Backgrounds", isDirectory: true)
        try FileManager.default.createDirectory(
            at: legacyBackgrounds,
            withIntermediateDirectories: true
        )
        try Data(base64Encoded: pngBase64)!.write(
            to: legacyBackgrounds.appendingPathComponent("legacy.png")
        )
        let legacyURL = store.themesDirectory.appendingPathComponent("Legacy.yml")
        try "version: 1\nwindow:\n  backgroundImage: Backgrounds/legacy.png\n"
            .write(to: legacyURL, atomically: true, encoding: .utf8)

        let reloaded = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacyURL.path))
        let folder = reloaded.presetDirectoryURL(for: "Legacy")
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: folder.appendingPathComponent("theme.yml").path))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: folder.appendingPathComponent("Backgrounds/legacy.png").path))
        let preset = try XCTUnwrap(reloaded.presets.first { $0.id == "Legacy" })
        XCTAssertEqual(preset.theme?.window.backgroundImage, "Backgrounds/legacy.png")
        XCTAssertNotNil(reloaded.backgroundImageURL(for: preset))
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: legacyBackgrounds.path))
    }

    func testLegacyActiveBackgroundMigratesToCurrentAndRemovesRootFolder() throws {
        let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        let legacyBackgrounds = store.preferencesDirectory
            .appendingPathComponent("Backgrounds", isDirectory: true)
        try FileManager.default.createDirectory(
            at: legacyBackgrounds,
            withIntermediateDirectories: true
        )
        try Data(base64Encoded: pngBase64)!.write(
            to: legacyBackgrounds.appendingPathComponent("legacy.png")
        )
        store.update { $0.window.backgroundImage = "Backgrounds/legacy.png" }
        store.flush()

        let reloaded = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacyBackgrounds.path))
        XCTAssertEqual(reloaded.theme.window.backgroundImage, "Current/Backgrounds/legacy.png")
        XCTAssertNotNil(reloaded.backgroundImageURL)
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: reloaded.currentBackgroundsDirectory.appendingPathComponent("legacy.png").path))
    }

    func testDeletingActivePresetMovesBackgroundToCurrent() throws {
        let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        let sourceURL = tempDirectory.appendingPathComponent("delete-bg.png")
        try Data(base64Encoded: pngBase64)!.write(to: sourceURL)

        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        try store.setBackgroundImage(from: sourceURL)
        try store.saveCurrentAsPreset(named: "Mine")
        store.flush()
        try store.deletePreset(id: "Mine")
        store.flush()

        let backgroundURL = try XCTUnwrap(store.backgroundImageURL)
        XCTAssertTrue(backgroundURL.path.contains("/Current/Backgrounds/"))
        XCTAssertEqual(store.theme.window.backgroundImage, "Current/Backgrounds/\(backgroundURL.lastPathComponent)")
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: store.preferencesDirectory.appendingPathComponent("Backgrounds").path))
    }

    func testWallpaperProviderUsesBuiltInMacOSWallpaper() throws {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let light = try XCTUnwrap(
            ThemeWallpaperProvider.defaultWallpaperURL(for: version, colorScheme: .light)
        )
        let dark = try XCTUnwrap(
            ThemeWallpaperProvider.defaultWallpaperURL(for: version, colorScheme: .dark)
        )
        for url in [light, dark] {
            XCTAssertTrue(url.path.hasPrefix("/System/Library/"))
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        }
        XCTAssertNotNil(ThemeWallpaperProvider.shared.image(for: .light))
        XCTAssertNotNil(ThemeWallpaperProvider.shared.image(for: .dark))
    }

    func testDefaultAppearanceMaterialFollowsMacOSVersion() {
        XCTAssertEqual(
            AppSettings.defaultAppearanceStyle(
                for: OperatingSystemVersion(majorVersion: 15, minorVersion: 0, patchVersion: 0)
            ),
            .frostedGlass
        )
        XCTAssertEqual(
            AppSettings.defaultAppearanceStyle(
                for: OperatingSystemVersion(majorVersion: 14, minorVersion: 0, patchVersion: 0)
            ),
            .frostedGlass
        )
        XCTAssertEqual(
            AppSettings.defaultAppearanceStyle(
                for: OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)
            ),
            .liquidGlass
        )
    }

    func testBackgroundImageIsCopiedIntoCurrentFolder() throws {
        // 1x1 PNG
        let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        let sourceURL = tempDirectory.appendingPathComponent("wallpaper.png")
        try Data(base64Encoded: pngBase64)!.write(to: sourceURL)

        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        try store.setBackgroundImage(from: sourceURL)

        let relative = try XCTUnwrap(store.theme.window.backgroundImage)
        XCTAssertTrue(relative.hasPrefix("Current/Backgrounds/"))
        let copiedURL = try XCTUnwrap(store.backgroundImageURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copiedURL.path))
        XCTAssertEqual(copiedURL.deletingLastPathComponent().lastPathComponent, "Backgrounds")
        XCTAssertEqual(copiedURL.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent, "Current")
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: store.preferencesDirectory.appendingPathComponent("Backgrounds").path))

        // 原图删除后主题仍然有效
        try FileManager.default.removeItem(at: sourceURL)
        XCTAssertNotNil(store.backgroundImageURL)

        store.clearBackgroundImage()
        XCTAssertNil(store.backgroundImageURL)
    }

    func testResetToDefaultOnlyResetsTheme() {
        let store = ThemeStore(preferencesDirectory: tempDirectory, legacy: legacy())
        store.update { config in
            config.text.input.size = 24
            config.window.material = .none
            config.layout.density = .compact
        }
        XCTAssertNotEqual(store.theme, ThemeConfig.builtinDefault)
        store.resetToDefault()
        XCTAssertEqual(store.theme, ThemeConfig.builtinDefault)
    }
}

final class ThemeANSITests: XCTestCase {

    private func theme(lightRed: String = "#F25959",
                       terminalSize: Double = 13,
                       enabled: Bool = true) -> ThemeConfig {
        var config = ThemeConfig.builtinDefault
        config.ansi.enabled = enabled
        config.ansi.scheme = .light
        config.ansi.light.normal[1] = lightRed
        config.text.terminal.size = terminalSize
        config.text.output.size = 17
        return config
    }

    func testANSIParserUsesThemePaletteAndFont() throws {
        let config = theme(lightRed: "#010203")
        let attr = ANSIParser.parse("\u{1B}[31mX\u{1B}[0m", theme: config)
        XCTAssertEqual(attr.string, "X")
        let color = try XCTUnwrap(attr.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)
        let rgb = try XCTUnwrap(color.usingColorSpace(.sRGB))
        XCTAssertEqual(rgb.redComponent, 1.0 / 255, accuracy: 0.005)
        XCTAssertEqual(rgb.greenComponent, 2.0 / 255, accuracy: 0.005)
        XCTAssertEqual(rgb.blueComponent, 3.0 / 255, accuracy: 0.005)

        let font = try XCTUnwrap(attr.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
        XCTAssertEqual(font.pointSize, 17, accuracy: 0.1)
    }

    func testANSIParserStripsWhenDisabled() {
        let config = theme(enabled: false)
        let attr = ANSIParser.parse("\u{1B}[31mX\u{1B}[0m", theme: config)
        XCTAssertEqual(attr.string, "X")
    }

    func testTerminalRecolorsExistingScreenAfterThemeChange() throws {
        let terminal = TerminalEmulator(cols: 10, rows: 2)
        terminal.feed(Data("\u{1B}[31mX".utf8))

        let redFirst = theme(lightRed: "#FF0000")
        let first = terminal.render(theme: redFirst)
        let firstColor = try XCTUnwrap(first.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)
        XCTAssertEqual(try XCTUnwrap(firstColor.usingColorSpace(.sRGB)).redComponent, 1, accuracy: 0.01)

        let redSecond = theme(lightRed: "#0000FF")
        let second = terminal.render(theme: redSecond)
        let secondColor = try XCTUnwrap(second.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)
        XCTAssertEqual(try XCTUnwrap(secondColor.usingColorSpace(.sRGB)).blueComponent, 1, accuracy: 0.01)
    }

    func testTerminalUsesThemeFontSize() throws {
        let terminal = TerminalEmulator(cols: 10, rows: 2)
        terminal.feed(Data("X".utf8))
        let rendered = terminal.render(theme: theme(terminalSize: 19))
        let font = try XCTUnwrap(rendered.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
        XCTAssertEqual(font.pointSize, 19, accuracy: 0.1)
    }
}

final class ThemeFontTests: XCTestCase {

    func testFontSizeAndFamilyFallback() {
        var config = ThemeConfig.builtinDefault
        config.text.output.size = 21
        config.text.output.font = "ThisFontDoesNotExist"
        let font = ThemeFonts.outputFont(theme: config)
        XCTAssertEqual(font.pointSize, 21, accuracy: 0.1)
        XCTAssertTrue(font.isFixedPitch || font.fontName.contains("Mono") || font.fontName.contains("SFMono"))

        let bold = ThemeFonts.outputFont(theme: config, bold: true)
        XCTAssertEqual(bold.pointSize, 21, accuracy: 0.1)
    }

    func testLineHeightsFollowFontSize() {
        var config = ThemeConfig.builtinDefault
        config.text.output.size = 13
        let small = ThemeFonts.outputLineHeight(theme: config)
        config.text.output.size = 22
        let large = ThemeFonts.outputLineHeight(theme: config)
        XCTAssertGreaterThan(large, small)

        config.text.input.size = 18
        let inputSmall = ThemeFonts.inputLineHeight(theme: config)
        config.text.input.size = 30
        let inputLarge = ThemeFonts.inputLineHeight(theme: config)
        XCTAssertGreaterThan(inputLarge, inputSmall)
    }

    func testDensityMetrics() {
        var config = ThemeConfig.builtinDefault
        config.layout.density = .compact
        XCTAssertLessThan(config.metrics.outerPadding, ThemeConfig.builtinDefault.metrics.outerPadding)

        config.layout.density = .custom
        config.layout.horizontalPadding = 28
        XCTAssertEqual(config.metrics.outerPadding, 28)
        XCTAssertEqual(config.normalized().layout.horizontalPadding, 28)
    }
}
