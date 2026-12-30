//
//  ThemePreviewView.swift
//  RunProcess
//
//  主题缩略图：在当前 macOS 版本的默认壁纸上，放一个不可交互的迷你 App 窗口。
//  窗口复用 App 的材质、背景图、字体、颜色与布局比例，但不是可交互的真实窗口。
//

import SwiftUI
internal import AppKit

// MARK: - 当前 macOS 的默认壁纸

final class ThemeWallpaperProvider {
    static let shared = ThemeWallpaperProvider()

    private let cache = NSCache<NSString, NSImage>()

    private init() {}

    func image(for colorScheme: ColorScheme) -> NSImage? {
        guard let url = Self.defaultWallpaperURL(
            for: ProcessInfo.processInfo.operatingSystemVersion,
            colorScheme: colorScheme
        ) else { return nil }
        let key = url.path as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let image = NSImage(contentsOf: url) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }

    /// 不同 macOS 版本使用各自默认壁纸的缩略图，并随浅色 / 深色外观切换版本。
    static func defaultWallpaperURL(for version: OperatingSystemVersion,
                                    colorScheme: ColorScheme = .light) -> URL? {
        let thumbnails = "/System/Library/Desktop Pictures/.thumbnails/"
        let dark = colorScheme == .dark
        let candidates: [String]
        switch version.majorVersion {
        case 26:
            candidates = [
                "/System/Library/ExtensionKit/Extensions/NeptuneOneWallpaper.appex/Contents/Resources/thumbnail.heic",
                "/System/Library/Wallpapers/.default/DefaultAerial.jpg",
                "/System/Library/Wallpapers/.default/DefaultAerial.heic",
                thumbnails + "Sonoma.heic"
            ]
        case 15:
            let resources = "/System/Library/ExtensionKit/Extensions/WallpaperSequoiaExtension.appex/Contents/Resources/"
            candidates = [
                resources + (dark ? "thumbnail dark.heic" : "thumbnail light.heic"),
                resources + "thumbnail.heic",
                thumbnails + "Sequoia.heic",
                thumbnails + "Sonoma.heic"
            ]
        case 14:
            candidates = [
                thumbnails + (dark ? "Sonoma Dark.heic" : "Sonoma Light.heic"),
                thumbnails + "Sonoma.heic",
                "/System/Library/Desktop Pictures/Sonoma.heic",
                thumbnails + "Ventura Graphic.heic"
            ]
        case 13:
            candidates = [
                thumbnails + (dark ? "Ventura Graphic Dark.heic" : "Ventura Graphic Light.heic"),
                thumbnails + "Ventura Graphic.heic",
                thumbnails + "Sonoma.heic"
            ]
        case 12:
            candidates = [
                thumbnails + (dark ? "Monterey Graphic Dark.heic" : "Monterey Graphic Light.heic"),
                thumbnails + "Monterey Graphic.heic",
                thumbnails + "Ventura Graphic.heic"
            ]
        case 11:
            candidates = [
                thumbnails + (dark ? "Big Sur Dark.heic" : "Big Sur Light.heic"),
                thumbnails + "Big Sur.heic",
                thumbnails + "Big Sur Light.heic"
            ]
        case 10 where version.minorVersion == 15:
            candidates = [
                thumbnails + (dark ? "Catalina Dark.heic" : "Catalina Light.heic"),
                thumbnails + "Catalina.heic",
                thumbnails + "Big Sur.heic"
            ]
        default:
            if let screen = NSScreen.main ?? NSScreen.screens.first,
               let current = NSWorkspace.shared.desktopImageURL(for: screen),
               FileManager.default.fileExists(atPath: current.path) {
                return current
            }
            candidates = [thumbnails + "Sonoma.heic"]
        }
        let fm = FileManager.default
        for path in candidates where fm.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }
}

// MARK: - 迷你窗口预览

struct ThemePreviewView: View {
    let theme: ThemeConfig
    let uiMode: MainUIMode
    var backgroundImageURL: URL? = nil
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / 160
            ZStack {
                wallpaper
                previewWindow(scale: scale)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .clipped()
        // 预览只是图片式展示，不接受点击、输入或焦点。
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var wallpaper: some View {
        if let image = ThemeWallpaperProvider.shared.image(for: colorScheme) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Color(nsColor: NSColor.windowBackgroundColor)
        }
    }

    @ViewBuilder
    private func previewWindow(scale: CGFloat) -> some View {
        if uiMode == .lite {
            liteWindow(scale: scale)
        } else {
            classicWindow(scale: scale)
        }
    }

    // MARK: Classic 迷你窗口

    private func classicWindow(scale s: CGFloat) -> some View {
        let radius = max(3, 6 * s)
        return VStack(spacing: 0) {
            HStack(spacing: 2.2 * s) {
                trafficLights(scale: s)
                Spacer(minLength: 0)
                Text("RunProcess")
                    .font(.system(size: max(4, 5.4 * s), weight: .semibold))
                    .foregroundColor(.secondary.opacity(0.8))
                Spacer(minLength: 0)
                Color.clear.frame(width: 12 * s, height: 1)
            }
            .padding(.horizontal, 4.5 * s)
            .frame(height: 10 * s)

            HStack(spacing: 2.5 * s) {
                Image(systemName: "terminal")
                    .font(.system(size: max(4, 6 * s)))
                    .foregroundColor(.secondary)
                Text("echo Hello")
                    .font(previewFont(for: .input, scale: s))
                    .fontWeight(.medium)
                    .foregroundColor(Color(nsColor: theme.textColor(for: .input)))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4 * s)
            .padding(.vertical, 2.6 * s)
            .background(
                RoundedRectangle(cornerRadius: 3.5 * s, style: .continuous)
                    .fill(Color(NSColor.controlBackgroundColor).opacity(0.6))
            )
            .padding(.horizontal, 4.5 * s)
            .padding(.top, 2.5 * s)

            outputText(scale: s)
                .padding(.horizontal, 5 * s)
                .padding(.vertical, 3 * s)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .frame(width: 96 * s, height: 56 * s, alignment: .top)
        .background(windowBackground(radius: radius))
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(Color.primary.opacity(0.14), lineWidth: max(0.4, 0.6 * s))
        )
        .shadow(color: .black.opacity(0.28), radius: 4 * s, x: 0, y: 2 * s)
    }

    // MARK: Lite 迷你窗口

    private func liteWindow(scale s: CGFloat) -> some View {
        let radius = max(3, 6 * s)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Image(systemName: "terminal.fill")
                    .font(.system(size: max(4, 6 * s)))
                    .foregroundColor(.secondary.opacity(0.4))
                    .frame(width: 13 * s, height: 13 * s)
                Text("echo Hello")
                    .font(previewFont(for: .input, scale: s))
                    .fontWeight(.medium)
                    .foregroundColor(Color(nsColor: theme.textColor(for: .input)))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(height: 13 * s)
            .padding(.horizontal, 2.5 * s)

            Divider().opacity(0.5)

            outputText(scale: s)
                .padding(.horizontal, 5 * s)
                .padding(.vertical, 3 * s)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 96 * s, height: 39 * s, alignment: .top)
        .background(liteWindowBackground(radius: radius))
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(Color.primary.opacity(0.10), lineWidth: max(0.4, 0.6 * s))
        )
        .shadow(color: .black.opacity(0.24), radius: 4 * s, x: 0, y: 2 * s)
    }

    // MARK: 窗口外观

    private func trafficLights(scale s: CGFloat) -> some View {
        HStack(spacing: 2.2 * s) {
            Circle()
                .fill(Color(red: 1.0, green: 0.37, blue: 0.34))
                .frame(width: 2.8 * s, height: 2.8 * s)
            Circle()
                .fill(Color(red: 1.0, green: 0.74, blue: 0.18))
                .frame(width: 2.8 * s, height: 2.8 * s)
            Circle()
                .fill(Color(red: 0.15, green: 0.79, blue: 0.25))
                .frame(width: 2.8 * s, height: 2.8 * s)
        }
        .frame(width: 11 * s, height: 3.2 * s)
    }

    @ViewBuilder
    private func windowBackground(radius: CGFloat) -> some View {
        ZStack {
            // Classic 真实窗口在桌面壁纸上的材质：窗口内实时混合。
            AdaptiveGlassBackground(
                style: theme.effectiveMaterial,
                material: .sidebar,
                blendingMode: .withinWindow,
                cornerRadius: radius
            )
            ThemeBackgroundImageLayer(
                url: backgroundImageURL,
                opacity: theme.window.backgroundImageOpacity
            )
        }
    }

    @ViewBuilder
    private func liteWindowBackground(radius: CGFloat) -> some View {
        ZStack {
            switch theme.effectiveMaterial {
            case .none:
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color(NSColor.windowBackgroundColor))
            case .frostedGlass:
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(.ultraThinMaterial)
            case .liquidGlass:
                #if compiler(>=6.2)
                if #available(macOS 26.0, *) {
                    Color.clear
                        .glassEffect(.regular, in: .rect(cornerRadius: radius))
                } else {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(.ultraThinMaterial)
                }
                #else
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(.ultraThinMaterial)
                #endif
            }
            ThemeBackgroundImageLayer(
                url: backgroundImageURL,
                opacity: theme.window.backgroundImageOpacity
            )
        }
    }

    // MARK: 文字

    private func previewFont(for target: ThemeTextTarget, scale s: CGFloat) -> Font {
        let style = theme.textSettings(for: target)
        let size = max(4, CGFloat(style.size) * s * 0.46)
        if let family = style.font, !family.isEmpty {
            return .custom(family, size: size)
        }
        return .system(size: size, weight: .regular, design: .monospaced)
    }

    private func outputText(scale s: CGFloat) -> some View {
        let base = Color(nsColor: theme.textColor(for: .output))
        let palette = theme.effectiveANSIPalette().nsNormal
        let green = theme.ansi.enabled && palette.count > 2
            ? Color(nsColor: palette[2]) : base
        let cyan = theme.ansi.enabled && palette.count > 6
            ? Color(nsColor: palette[6]) : base
        let combined = Text("Hello").foregroundColor(green)
            + Text(", RunProcess\n").foregroundColor(base)
            + Text("Done").foregroundColor(cyan)
        return combined
            .font(previewFont(for: .output, scale: s))
            .lineSpacing(1.0 * s)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - 预设缩略图瓦片

/// 小尺寸预设缩略图 + 名称；右键用户预设可重命名或删除。
struct ThemePresetTile: View {
    let preset: ThemePreset
    let theme: ThemeConfig
    let uiMode: MainUIMode
    let backgroundImageURL: URL?
    let isSelected: Bool
    let onSelect: () -> Void
    let onProperties: () -> Void
    let onExport: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    var body: some View {
        let content = Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 4) {
                ThemePreviewView(
                    theme: theme,
                    uiMode: uiMode,
                    backgroundImageURL: backgroundImageURL
                )
                .aspectRatio(16.0 / 10.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(
                            isSelected ? Color.accentColor : Color.primary.opacity(0.12),
                            lineWidth: isSelected ? 1.5 : 0.8
                        )
                )
                .overlay(alignment: .topTrailing) {
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color.accentColor)
                            .padding(3)
                    }
                }
                .shadow(
                    color: .black.opacity(isSelected ? 0.14 : 0.05),
                    radius: isSelected ? 2 : 1,
                    y: 1
                )

                Text(preset.name)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? .primary : .secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 26, alignment: .topLeading)
            }
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.10) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(preset.name)
        .accessibilityLabel(preset.name)

        content.contextMenu {
            Button(NSLocalizedString("theme.preset.properties", comment: "")) { onProperties() }
            Button(NSLocalizedString("theme.preset.exportPackage", comment: "")) { onExport() }
            if !preset.isBuiltin {
                Divider()
                Button(NSLocalizedString("theme.preset.rename", comment: "")) { onRename() }
                Button(NSLocalizedString("theme.preset.delete", comment: ""), role: .destructive) {
                    onDelete()
                }
            }
        }
    }
}
