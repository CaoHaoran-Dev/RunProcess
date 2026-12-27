//
//  AppearancePane.swift
//  RunProcess
//
//  Created by Haoran on 2026/10/18.
//
//  设置 → 外观。整页按 HIG 分组：界面 / 主题 / 窗口 / 文字 / 终端配色 / 布局。
//  主题数据由 ThemeStore 持有（Preferences/theme.yml）。
//

import SwiftUI
internal import AppKit
import UniformTypeIdentifiers

struct AppearancePane: View {
    @ObservedObject private var store = ThemeStore.shared

    @State private var uiMode = AppSettings.mainUIMode
    @State private var textTarget: ThemeTextTarget = .input
    @State private var showResetConfirm = false
    @State private var message: String?
    @State private var showMessageAlert = false

    private static let availableFonts = ThemeFonts.availableFixedPitchFamilies()
    private static let accentPresets = [
        "#007AFF", "#AF52DE", "#FF2D55", "#FF9500", "#FFCC00", "#34C759", "#8E8E93"
    ]

    var body: some View {
        Group {
            if let warning = store.loadWarning {
                Section {
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            interfaceSection
            themeSection
            windowSection
            textSection
            terminalColorsSection
            layoutSection
            resetSection
        }
        .alert(
            NSLocalizedString("theme.alert.title", comment: ""),
            isPresented: $showMessageAlert
        ) {
            Button(NSLocalizedString("button.ok", comment: "")) {}
        } message: {
            Text(message ?? "")
        }
        .alert(
            NSLocalizedString("theme.reset.confirm.title", comment: ""),
            isPresented: $showResetConfirm
        ) {
            Button(NSLocalizedString("theme.reset.confirm.action", comment: ""), role: .destructive) {
                let store = self.store
                DispatchQueue.main.async { store.resetToDefault() }
            }
            Button(NSLocalizedString("button.cancel", comment: ""), role: .cancel) {}
        } message: {
            Text(NSLocalizedString("theme.reset.confirm.message", comment: ""))
        }
    }

    // MARK: - 界面

    private var interfaceSection: some View {
        Section {
            Picker(NSLocalizedString("settings.appearance.uiMode", comment: ""), selection: $uiMode) {
                ForEach(MainUIMode.allCases, id: \.self) { mode in
                    Text(NSLocalizedString(mode.displayNameKey, comment: "")).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: uiMode) { AppSettings.mainUIMode = $0 }
        } header: {
            Text(NSLocalizedString("settings.appearance.uiMode.header", comment: ""))
        } footer: {
            Text(NSLocalizedString("settings.appearance.uiMode.restartHint", comment: ""))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    // MARK: - 主题预设

    private var themeSection: some View {
        Section {
            HStack(spacing: 8) {
                Picker(NSLocalizedString("theme.preset.label", comment: ""), selection: presetBinding) {
                    Text(NSLocalizedString("theme.preset.custom", comment: "")).tag("custom")
                    ForEach(store.presets) { preset in
                        Text(preset.name).tag(preset.id)
                    }
                }
                .pickerStyle(.menu)

                Menu {
                    Button(NSLocalizedString("theme.preset.import", comment: "")) { importTheme() }
                    Button(NSLocalizedString("theme.preset.export", comment: "")) { exportTheme() }
                    Divider()
                    Button(NSLocalizedString("theme.preset.reload", comment: "")) { reloadTheme() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 15))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(NSLocalizedString("theme.preset.more", comment: ""))
            }
        } header: {
            Text(NSLocalizedString("theme.section.theme", comment: ""))
        } footer: {
            Text(NSLocalizedString("theme.preset.footer", comment: ""))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    // MARK: - 窗口

    private var windowSection: some View {
        Section {
            Picker(NSLocalizedString("theme.window.material", comment: ""), selection: materialBinding) {
                ForEach(AppearanceStyle.allCases.filter { $0.isSupported }, id: \.self) { style in
                    Text(NSLocalizedString(style.displayNameKey, comment: "")).tag(style)
                }
            }
            .pickerStyle(.segmented)

            accentRow

            LabeledContent(NSLocalizedString("theme.window.background", comment: "")) {
                HStack(spacing: 8) {
                    if let url = store.backgroundImageURL,
                       let image = NSImage(contentsOf: url) {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 56, height: 32)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    Button(NSLocalizedString(
                        store.theme.window.backgroundImage == nil
                            ? "theme.window.background.choose"
                            : "theme.window.background.replace",
                        comment: ""
                    )) {
                        chooseBackgroundImage()
                    }
                    if store.theme.window.backgroundImage != nil {
                        Button(NSLocalizedString("theme.window.background.remove", comment: "")) {
                            store.clearBackgroundImage()
                        }
                    }
                }
            }

            if store.theme.window.backgroundImage != nil {
                if store.backgroundImageURL == nil {
                    Label(
                        NSLocalizedString("theme.window.background.missing", comment: ""),
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.system(size: 11))
                    .foregroundColor(.orange)
                }
                LabeledContent(NSLocalizedString("theme.window.backgroundOpacity", comment: "")) {
                    HStack(spacing: 8) {
                        Slider(value: opacityBinding, in: 0...1)
                            .frame(minWidth: 110, idealWidth: 160, maxWidth: 200)
                        Text("\(Int((store.theme.window.backgroundImageOpacity * 100).rounded()))%")
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                            .frame(width: 40, alignment: .trailing)
                    }
                }
            }
        } header: {
            Text(NSLocalizedString("theme.section.window", comment: ""))
        } footer: {
            Text(NSLocalizedString("theme.window.footer", comment: ""))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    private var accentRow: some View {
        LabeledContent(NSLocalizedString("theme.window.accent", comment: "")) {
            HStack(spacing: 8) {
                accentButton(hex: nil)
                ForEach(Self.accentPresets, id: \.self) { hex in
                    accentButton(hex: hex)
                }
                ColorPicker("", selection: accentBinding, supportsOpacity: false)
                    .labelsHidden()
                    .help(NSLocalizedString("theme.window.accent.custom", comment: ""))
                    .accessibilityLabel(NSLocalizedString("theme.window.accent.custom", comment: ""))
            }
        }
    }

    private func accentButton(hex: String?) -> some View {
        let isSelected = ThemeHexColor.normalized(hex) == ThemeHexColor.normalized(store.theme.window.accent)
        let fill = hex.map { ThemeHexColor.color($0) ?? .blue } ?? .accentColor
        return Button {
            updateTheme { $0.window.accent = hex }
        } label: {
            Circle()
                .fill(fill)
                .frame(width: 18, height: 18)
                .overlay(
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(.white)
                        .opacity(isSelected ? 1 : 0)
                )
                .overlay(
                    Circle()
                        .stroke(Color.primary.opacity(isSelected ? 0.85 : 0.15),
                                lineWidth: isSelected ? 2 : 1)
                )
        }
        .buttonStyle(.plain)
        .help(hex == nil
              ? NSLocalizedString("theme.window.accent.system", comment: "")
              : NSLocalizedString("theme.window.accent.preset", comment: ""))
        .accessibilityLabel(NSLocalizedString(
            hex == nil ? "theme.window.accent.system" : "theme.window.accent.preset",
            comment: ""
        ))
    }

    // MARK: - 文字

    private var textSection: some View {
        Section {
            Picker("", selection: $textTarget) {
                ForEach(ThemeTextTarget.allCases) { target in
                    Text(NSLocalizedString(target.titleKey, comment: "")).tag(target)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            let style = store.theme.textSettings(for: textTarget)

            Picker(NSLocalizedString("theme.text.font", comment: ""), selection: fontBinding) {
                Text(NSLocalizedString("theme.text.font.system", comment: "")).tag("")
                ForEach(Self.availableFonts, id: \.self) { family in
                    Text(family).tag(family)
                }
                if let importedFont = style.font, !importedFont.isEmpty,
                   !Self.availableFonts.contains(importedFont) {
                    Text(importedFont).tag(importedFont)
                }
            }
            .pickerStyle(.menu)

            LabeledContent(NSLocalizedString("theme.text.size", comment: "")) {
                HStack(spacing: 8) {
                    Slider(value: sizeBinding, in: sizeRange, step: 1)
                        .frame(minWidth: 110, idealWidth: 160, maxWidth: 200)
                    Text("\(Int(style.size.rounded())) pt")
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }

            LabeledContent(NSLocalizedString("theme.text.color", comment: "")) {
                HStack(spacing: 10) {
                    Toggle(NSLocalizedString("theme.text.color.system", comment: ""),
                           isOn: colorSystemBinding)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    ColorPicker("", selection: textColorBinding, supportsOpacity: false)
                        .labelsHidden()
                        .disabled(style.color == nil)
                        .accessibilityLabel(NSLocalizedString("theme.text.color", comment: ""))
                }
            }
        } header: {
            Text(NSLocalizedString("theme.section.text", comment: ""))
        } footer: {
            Text(NSLocalizedString("theme.text.footer", comment: ""))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    // MARK: - 终端配色

    private var terminalColorsSection: some View {
        Section {
            Toggle(NSLocalizedString("settings.output.colors.enabled", comment: ""),
                   isOn: ansiEnabledBinding)
            Picker(NSLocalizedString("theme.ansi.scheme", comment: ""), selection: ansiSchemeBinding) {
                ForEach(AppSettings.OutputColorScheme.allCases, id: \.self) { scheme in
                    Text(NSLocalizedString(scheme.displayNameKey, comment: "")).tag(scheme)
                }
            }
            .pickerStyle(.segmented)
            .disabled(!store.theme.ansi.enabled)

            SettingsNavigationRow(value: SettingsSubpage.themePalette) {
                Text(NSLocalizedString("theme.ansi.palette", comment: ""))
                    .font(.system(size: 13))
            }
            .disabled(!store.theme.ansi.enabled)
        } header: {
            Text(NSLocalizedString("theme.section.terminal", comment: ""))
        } footer: {
            Text(NSLocalizedString("theme.ansi.footer", comment: ""))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    // MARK: - 布局

    private var layoutSection: some View {
        Section {
            Picker(NSLocalizedString("theme.layout.density", comment: ""), selection: densityBinding) {
                ForEach(ThemeDensity.allCases, id: \.self) { density in
                    Text(NSLocalizedString(density.displayNameKey, comment: "")).tag(density)
                }
            }
            .pickerStyle(.menu)

            if store.theme.layout.density == .custom {
                LabeledContent(NSLocalizedString("theme.layout.padding", comment: "")) {
                    HStack(spacing: 8) {
                        Slider(value: paddingBinding, in: 8...32, step: 1)
                            .frame(minWidth: 110, idealWidth: 160, maxWidth: 200)
                        Text("\(Int((store.theme.layout.horizontalPadding ?? 20).rounded())) pt")
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
        } header: {
            Text(NSLocalizedString("theme.section.layout", comment: ""))
        } footer: {
            Text(NSLocalizedString("theme.layout.footer", comment: ""))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    // MARK: - 恢复默认

    private var resetSection: some View {
        Section {
            Button(role: .destructive) {
                showResetConfirm = true
            } label: {
                Text(NSLocalizedString("theme.reset.button", comment: ""))
            }
        }
    }

    // MARK: - 绑定

    private var presetBinding: Binding<String> {
        Binding(
            get: { store.currentPresetID() },
            set: { newValue in
                guard newValue != "custom" else { return }
                applyPresetDeferred(newValue)
            }
        )
    }

    private var materialBinding: Binding<AppearanceStyle> {
        Binding(
            get: { store.theme.window.material },
            set: { newValue in updateTheme { $0.window.material = newValue } }
        )
    }

    private var accentBinding: Binding<Color> {
        Binding(
            get: { ThemeHexColor.color(store.theme.window.accent) ?? .accentColor },
            set: { newValue in
                guard let hex = ThemeHexColor.hex(newValue) else { return }
                updateTheme { $0.window.accent = hex }
            }
        )
    }

    private var opacityBinding: Binding<Double> {
        Binding(
            get: { store.theme.window.backgroundImageOpacity },
            set: { newValue in updateTheme { $0.window.backgroundImageOpacity = newValue } }
        )
    }

    private var ansiEnabledBinding: Binding<Bool> {
        Binding(
            get: { store.theme.ansi.enabled },
            set: { newValue in updateTheme { $0.ansi.enabled = newValue } }
        )
    }

    private var ansiSchemeBinding: Binding<AppSettings.OutputColorScheme> {
        Binding(
            get: { store.theme.ansi.scheme },
            set: { newValue in updateTheme { $0.ansi.scheme = newValue } }
        )
    }

    private var densityBinding: Binding<ThemeDensity> {
        Binding(
            get: { store.theme.layout.density },
            set: { newValue in
                updateTheme { config in
                    if newValue == .custom, config.layout.horizontalPadding == nil {
                        config.layout.horizontalPadding = Double(config.metrics.outerPadding)
                    }
                    config.layout.density = newValue
                }
            }
        )
    }

    private var paddingBinding: Binding<Double> {
        Binding(
            get: { store.theme.layout.horizontalPadding ?? 20 },
            set: { newValue in updateTheme { $0.layout.horizontalPadding = newValue } }
        )
    }

    private var fontBinding: Binding<String> {
        Binding(
            get: { store.theme.textSettings(for: textTarget).font ?? "" },
            set: { newValue in
                updateTextStyle { $0.font = newValue.isEmpty ? nil : newValue }
            }
        )
    }

    private var sizeBinding: Binding<Double> {
        Binding(
            get: { store.theme.textSettings(for: textTarget).size },
            set: { newValue in updateTextStyle { $0.size = newValue } }
        )
    }

    private var sizeRange: ClosedRange<Double> {
        textTarget == .input ? 12...32 : 10...24
    }

    private var textColorBinding: Binding<Color> {
        Binding(
            get: {
                let style = store.theme.textSettings(for: textTarget)
                return ThemeHexColor.color(style.color)
                    ?? Color(nsColor: store.theme.textColor(for: textTarget))
            },
            set: { newValue in
                guard let hex = ThemeHexColor.hex(newValue) else { return }
                updateTextStyle { $0.color = hex }
            }
        )
    }

    private var colorSystemBinding: Binding<Bool> {
        Binding(
            get: { store.theme.textSettings(for: textTarget).color == nil },
            set: { isSystem in
                if isSystem {
                    updateTextStyle { $0.color = nil }
                } else {
                    let fallback = ThemeHexColor.hex(NSColor.labelColor) ?? "#000000"
                    updateTextStyle { if $0.color == nil { $0.color = fallback } }
                }
            }
        )
    }

    /// SwiftUI 可能在视图更新过程中调用 Binding 的 setter。直接改 @Published
    /// 会报 “Publishing changes from within view updates is not allowed”，
    /// 所以统一推到下一个主队列回合再发布。
    private func updateTheme(_ mutate: @escaping (inout ThemeConfig) -> Void) {
        let store = self.store
        DispatchQueue.main.async {
            store.update(mutate)
        }
    }

    private func applyPresetDeferred(_ id: String) {
        let store = self.store
        DispatchQueue.main.async {
            store.applyPreset(id: id)
        }
    }

    private func updateTextStyle(_ body: @escaping (inout ThemeTextStyle) -> Void) {
        updateTheme { config in
            var style = config.textSettings(for: textTarget)
            body(&style)
            switch textTarget {
            case .input:    config.text.input = style
            case .output:   config.text.output = style
            case .terminal: config.text.terminal = style
            }
        }
    }

    // MARK: - 动作

    private var themeContentTypes: [UTType] {
        var types: [UTType] = []
        if let yml = UTType(filenameExtension: "yml") { types.append(yml) }
        if let yaml = UTType(filenameExtension: "yaml") { types.append(yaml) }
        return types.isEmpty ? [.plainText] : types
    }

    private func chooseBackgroundImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = NSLocalizedString("theme.window.background.choose", comment: "")
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try store.setBackgroundImage(from: url)
            } catch {
                present(error.localizedDescription)
            }
        }
    }

    private func importTheme() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = themeContentTypes
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = NSLocalizedString("theme.preset.import", comment: "")
        if panel.runModal() == .OK, let url = panel.url {
            do {
                if let warning = try store.importTheme(from: url) {
                    present(warning)
                }
            } catch {
                present(error.localizedDescription)
            }
        }
    }

    private func exportTheme() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = themeContentTypes
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "RunProcess-Theme.yml"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try store.exportTheme(to: url)
            } catch {
                present(error.localizedDescription)
            }
        }
    }

    private func reloadTheme() {
        if !store.reloadFromDisk() {
            present(store.loadWarning ?? NSLocalizedString("theme.error.invalid", comment: ""))
        }
    }

    private func present(_ text: String) {
        message = text
        showMessageAlert = true
    }
}
