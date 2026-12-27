//
//  ThemePaletteView.swift
//  RunProcess
//
//  外观 › 终端配色 › 调色板：编辑 ANSI 的 16 个槽位（浅色 / 深色各一套）。
//

import SwiftUI

struct ThemePaletteView: View {
    @ObservedObject private var store = ThemeStore.shared
    @State private var editingDark = false
    @State private var showResetConfirm = false

    private static let colorNameKeys = [
        "theme.ansi.color.black",
        "theme.ansi.color.red",
        "theme.ansi.color.green",
        "theme.ansi.color.yellow",
        "theme.ansi.color.blue",
        "theme.ansi.color.magenta",
        "theme.ansi.color.cyan",
        "theme.ansi.color.white"
    ]

    var body: some View {
        Form {
            Section {
                Picker("", selection: $editingDark) {
                    Text(NSLocalizedString("theme.ansi.palette.light", comment: "")).tag(false)
                    Text(NSLocalizedString("theme.ansi.palette.dark", comment: "")).tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            } footer: {
                Text(NSLocalizedString("theme.ansi.palette.modeFooter", comment: ""))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Section {
                paletteGrid(bright: false)
            } header: {
                Text(NSLocalizedString("theme.ansi.palette.normal", comment: ""))
            }

            Section {
                paletteGrid(bright: true)
            } header: {
                Text(NSLocalizedString("theme.ansi.palette.bright", comment: ""))
            }

            Section {
                Button(role: .destructive) {
                    showResetConfirm = true
                } label: {
                    Text(NSLocalizedString("theme.ansi.palette.reset", comment: ""))
                }
            } footer: {
                Text(NSLocalizedString("theme.ansi.palette.footer", comment: ""))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 540)
        .frame(maxWidth: .infinity)
        .navigationTitle(NSLocalizedString("theme.ansi.palette.title", comment: ""))
        .alert(
            NSLocalizedString("theme.ansi.palette.reset.title", comment: ""),
            isPresented: $showResetConfirm
        ) {
            Button(NSLocalizedString("theme.ansi.palette.reset.action", comment: ""), role: .destructive) {
                updateTheme { config in
                    config.ansi.light = .systemLight
                    config.ansi.dark = .systemDark
                }
            }
            Button(NSLocalizedString("button.cancel", comment: ""), role: .cancel) {}
        } message: {
            Text(NSLocalizedString("theme.ansi.palette.reset.message", comment: ""))
        }
    }

    private func paletteGrid(bright: Bool) -> some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 16),
                GridItem(.flexible(), spacing: 16)
            ],
            alignment: .leading,
            spacing: 10
        ) {
            ForEach(0..<8, id: \.self) { index in
                ColorPicker(
                    NSLocalizedString(Self.colorNameKeys[index], comment: ""),
                    selection: colorBinding(index: index, bright: bright),
                    supportsOpacity: false
                )
                .font(.system(size: 12))
            }
        }
        .padding(.vertical, 4)
    }

    /// 同 AppearancePane：Binding setter 可能发生在视图更新周期里，延迟发布。
    private func updateTheme(_ mutate: @escaping (inout ThemeConfig) -> Void) {
        let store = self.store
        DispatchQueue.main.async {
            store.update(mutate)
        }
    }

    private func colorBinding(index: Int, bright: Bool) -> Binding<Color> {
        Binding(
            get: {
                let palette = editingDark ? store.theme.ansi.dark : store.theme.ansi.light
                let hex = bright ? palette.bright[index] : palette.normal[index]
                return ThemeHexColor.color(hex) ?? .black
            },
            set: { newColor in
                guard let hex = ThemeHexColor.hex(newColor) else { return }
                updateTheme { config in
                    if editingDark {
                        if bright {
                            config.ansi.dark.bright[index] = hex
                        } else {
                            config.ansi.dark.normal[index] = hex
                        }
                    } else {
                        if bright {
                            config.ansi.light.bright[index] = hex
                        } else {
                            config.ansi.light.normal[index] = hex
                        }
                    }
                }
            }
        )
    }
}
