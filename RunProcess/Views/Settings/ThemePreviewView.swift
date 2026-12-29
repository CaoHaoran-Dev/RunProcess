//
//  ThemePreviewView.swift
//  RunProcess
//
//  主题预览：用当前主题的背景、强调色、文字颜色和终端配色画一个迷你窗口。
//

import SwiftUI
internal import AppKit

struct ThemePreviewView: View {
    let theme: ThemeConfig
    var backgroundImageURL: URL?

    private static let imageCache = NSCache<NSString, NSImage>()

    var body: some View {
        GeometryReader { geo in
            let unit = min(geo.size.width / 160, geo.size.height / 100)
            ZStack {
                backdrop
                if let image = backgroundImage {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .opacity(theme.window.backgroundImageOpacity)
                }
                fauxWindow(unit: unit)
                    .padding(10 * unit)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .clipped()
    }

    private var backgroundImage: NSImage? {
        guard let url = backgroundImageURL else { return nil }
        let key = url.path as NSString
        if let cached = Self.imageCache.object(forKey: key) { return cached }
        guard let image = NSImage(contentsOf: url) else { return nil }
        Self.imageCache.setObject(image, forKey: key)
        return image
    }

    private var accent: Color { theme.accentSwiftUIColor }

    private var backdrop: some View {
        ZStack {
            Color(nsColor: NSColor.windowBackgroundColor)
            switch theme.effectiveMaterial {
            case .none:
                EmptyView()
            case .frostedGlass:
                LinearGradient(
                    colors: [accent.opacity(0.22), Color.white.opacity(0.05)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            case .liquidGlass:
                LinearGradient(
                    colors: [
                        accent.opacity(0.38),
                        Color.white.opacity(0.10),
                        accent.opacity(0.16)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }

    private var palette: [Color] {
        if theme.ansi.enabled {
            let normal = theme.effectiveANSIPalette().nsNormal
            return [normal[1], normal[2], normal[3], normal[4], normal[5], normal[6]]
                .map { Color(nsColor: $0) }
        }
        return [
            accent,
            accent.opacity(0.65),
            Color.secondary,
            Color.secondary.opacity(0.6)
        ]
    }

    private func fauxWindow(unit: CGFloat) -> some View {
        let inputColor = Color(nsColor: theme.textColor(for: .input))
        let outputColor = Color(nsColor: theme.textColor(for: .output))
        let radius = 5 * unit
        let colors = palette
        return VStack(spacing: 0) {
            HStack(spacing: 3 * unit) {
                ForEach(0..<3, id: \.self) { _ in
                    Circle()
                        .fill(Color.secondary.opacity(0.45))
                        .frame(width: 3.2 * unit, height: 3.2 * unit)
                }
                Spacer()
                RoundedRectangle(cornerRadius: 1.5 * unit)
                    .fill(accent)
                    .frame(width: 18 * unit, height: 3 * unit)
            }
            .padding(.horizontal, 6 * unit)
            .padding(.vertical, 4.5 * unit)
            .background(accent.opacity(0.16))

            HStack(spacing: 4 * unit) {
                Image(systemName: "terminal.fill")
                    .font(.system(size: 6.5 * unit))
                    .foregroundColor(.secondary.opacity(0.55))
                Text("ls -la")
                    .font(.system(size: 7.5 * unit, weight: .medium, design: .monospaced))
                    .foregroundColor(inputColor)
                Spacer(minLength: 0)
                Circle()
                    .fill(accent)
                    .frame(width: 4 * unit, height: 4 * unit)
            }
            .padding(.horizontal, 6 * unit)
            .padding(.vertical, 4 * unit)
            .background(Color(nsColor: NSColor.controlBackgroundColor).opacity(0.55))

            VStack(alignment: .leading, spacing: 3 * unit) {
                HStack(spacing: 2.5 * unit) {
                    RoundedRectangle(cornerRadius: unit)
                        .fill(outputColor.opacity(0.75))
                        .frame(width: 28 * unit, height: 2.6 * unit)
                    RoundedRectangle(cornerRadius: unit)
                        .fill(outputColor.opacity(0.35))
                        .frame(width: 16 * unit, height: 2.6 * unit)
                }
                HStack(spacing: 2.5 * unit) {
                    ForEach(Array(colors.prefix(5).enumerated()), id: \.offset) { item in
                        RoundedRectangle(cornerRadius: unit)
                            .fill(item.element)
                            .frame(width: CGFloat(max(4, 13 - item.offset)) * unit, height: 2.6 * unit)
                    }
                }
                HStack(spacing: 2.5 * unit) {
                    RoundedRectangle(cornerRadius: unit)
                        .fill(outputColor.opacity(0.45))
                        .frame(width: 12 * unit, height: 2.6 * unit)
                    RoundedRectangle(cornerRadius: unit)
                        .fill(accent.opacity(0.8))
                        .frame(width: 20 * unit, height: 2.6 * unit)
                }
                Spacer(minLength: 0)
                HStack(spacing: 2 * unit) {
                    ForEach(Array(colors.prefix(6).enumerated()), id: \.offset) { item in
                        RoundedRectangle(cornerRadius: unit)
                            .fill(item.element)
                            .frame(width: 5 * unit, height: 2.4 * unit)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 6 * unit)
            .padding(.vertical, 5 * unit)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Color(nsColor: NSColor.windowBackgroundColor).opacity(0.86))
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(Color.primary.opacity(0.14), lineWidth: max(0.5, unit))
        )
    }
}

/// 预设主题缩略图 + 名称；已选中的主题显示强调色描边和勾选标记。
struct ThemePresetTile: View {
    let preset: ThemePreset
    let theme: ThemeConfig
    let backgroundImageURL: URL?
    let isSelected: Bool
    let onSelect: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    var body: some View {
        let content = Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 6) {
                ThemePreviewView(theme: theme, backgroundImageURL: backgroundImageURL)
                    .aspectRatio(16.0 / 10.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(
                                isSelected ? Color.accentColor : Color.primary.opacity(0.12),
                                lineWidth: isSelected ? 2 : 1
                            )
                    )
                    .overlay(alignment: .topTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.accentColor)
                                .padding(4)
                        }
                    }
                    .shadow(
                        color: .black.opacity(isSelected ? 0.15 : 0.06),
                        radius: isSelected ? 3 : 1.5,
                        y: 1
                    )

                Text(preset.name)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? .primary : .secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .topLeading)
            }
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.10) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(preset.name)
        .accessibilityLabel(preset.name)

        if preset.isBuiltin {
            content
        } else {
            content.contextMenu {
                Button(NSLocalizedString("theme.preset.rename", comment: "")) { onRename() }
                Button(NSLocalizedString("theme.preset.delete", comment: ""), role: .destructive) {
                    onDelete()
                }
            }
        }
    }
}
