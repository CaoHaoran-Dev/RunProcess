//
//  ThemePreviewView.swift
//  RunProcess
//
//  主题缩略图：用真实的 ContentView 精简模式离屏渲染 App 窗口，
//  窗口后方铺 macOS 自带的壁纸缩略图，再作为图片显示在设置页里。
//

import SwiftUI
internal import AppKit

// MARK: - macOS 自带壁纸

@MainActor
final class ThemeWallpaperProvider {
    static let shared = ThemeWallpaperProvider()

    private let urls: [URL]
    private let cache = NSCache<NSString, NSImage>()

    private init() {
        let fm = FileManager.default
        var found: [URL] = []
        let thumbnailsDirectory = URL(
            fileURLWithPath: "/System/Library/Desktop Pictures/.thumbnails",
            isDirectory: true
        )
        if let items = try? fm.contentsOfDirectory(
            at: thumbnailsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) {
            let imageExtensions: Set<String> = ["heic", "jpg", "jpeg", "png"]
            found = items.filter { url in
                imageExtensions.contains(url.pathExtension.lowercased())
                    && !url.lastPathComponent.localizedCaseInsensitiveContains("Calibrate")
            }
        }
        if found.isEmpty {
            let fallbacks = [
                "/System/Library/CoreServices/DefaultDesktop.heic",
                "/System/Library/Desktop Pictures/Sonoma.heic"
            ]
            for path in fallbacks where fm.fileExists(atPath: path) {
                found.append(URL(fileURLWithPath: path))
            }
        }
        urls = found.sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }
    }

    /// 同一个预设始终使用同一张自带壁纸；内置默认主题使用 Sonoma 自带壁纸。
    func wallpaperURL(for key: String) -> URL? {
        guard !urls.isEmpty else { return nil }
        if key == ThemePreset.builtinID {
            let preferred = "Sonoma.heic"
            if let url = urls.first(where: { $0.lastPathComponent == preferred }) {
                return url
            }
        }
        let hash = Self.stableHash(key)
        return urls[Int(hash % UInt64(urls.count))]
    }

    func wallpaper(for key: String) -> NSImage? {
        guard let url = wallpaperURL(for: key) else { return nil }
        let cacheKey = url.path as NSString
        if let cached = cache.object(forKey: cacheKey) { return cached }
        guard let image = NSImage(contentsOf: url) else { return nil }
        cache.setObject(image, forKey: cacheKey)
        return image
    }

    private static func stableHash(_ string: String) -> UInt64 {
        var hash: UInt64 = 1469598103934665603
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return hash
    }
}

// MARK: - 离屏真实窗口渲染

@MainActor
final class ThemeThumbnailRenderer {
    static let shared = ThemeThumbnailRenderer()

    private let cache = NSCache<NSString, NSImage>()
    private let renderSize = CGSize(width: 480, height: 300)

    func image(theme: ThemeConfig,
               wallpaperKey: String,
               uiMode: MainUIMode,
               cacheKey: String) async -> NSImage? {
        let key = "\(cacheKey)|\(String(describing: theme))|\(uiMode.rawValue)|\(wallpaperKey)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let image = await render(theme: theme, wallpaperKey: wallpaperKey, uiMode: uiMode) else {
            return nil
        }
        guard !Task.isCancelled else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }

    private func render(theme: ThemeConfig,
                        wallpaperKey: String,
                        uiMode: MainUIMode) async -> NSImage? {
        // 用 App 的真实窗口视图渲染一个精简示例：一行命令 + 两行输出。
        let viewModel = CommandViewModel()
        viewModel.inputText = "echo Hello"
        viewModel.outputText = "Hello, RunProcess\nDone"
        viewModel.outputAttributed = ANSIParser.parse(
            "\u{1B}[32mHello\u{1B}[0m, RunProcess\n\u{1B}[36mDone\u{1B}[0m",
            theme: theme
        )
        let wallpaper = ThemeWallpaperProvider.shared.wallpaper(for: wallpaperKey)
        let root = ThemeThumbnailScene(
            theme: theme,
            uiMode: uiMode,
            wallpaper: wallpaper,
            viewModel: viewModel,
            renderSize: renderSize
        )
        let hosting = NSHostingView(rootView: root)
        hosting.frame = NSRect(origin: .zero, size: renderSize)
        hosting.wantsLayer = true

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: renderSize),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        // 放到屏幕外的区域，只用于离屏渲染，避免窗口闪现。
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        defer {
            window.orderOut(nil)
            window.close()
        }
        hosting.layoutSubtreeIfNeeded()

        // 等 SwiftUI 布局、AppKit 文本控件和材质完成绘制。
        try? await Task.sleep(nanoseconds: 80_000_000)
        guard !Task.isCancelled else { return nil }
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            return nil
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        let image = NSImage(size: renderSize)
        image.addRepresentation(rep)
        return image
    }
}

private struct ThemeThumbnailScene: View {
    let theme: ThemeConfig
    let uiMode: MainUIMode
    let wallpaper: NSImage?
    let viewModel: CommandViewModel
    let renderSize: CGSize

    var body: some View {
        ZStack {
            if let wallpaper {
                Image(nsImage: wallpaper)
                    .resizable()
                    .scaledToFill()
                    .frame(width: renderSize.width, height: renderSize.height)
                    .clipped()
            } else {
                Color(nsColor: NSColor.windowBackgroundColor)
            }

            // App 真实窗口（精简模式）：复用 ContentView 的布局、主题和材质，
            // 去掉操作按钮与选项行，只保留命令输入与示例输出。
            ContentView(
                viewModel: viewModel,
                previewMode: true,
                themeOverride: theme,
                uiModeOverride: uiMode
            )
            .frame(width: renderSize.width * 0.62)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: uiMode == .lite ? 12 : 9,
                    style: .continuous
                )
            )
            .shadow(color: .black.opacity(0.30), radius: 9, x: 0, y: 4)
        }
        .frame(width: renderSize.width, height: renderSize.height)
        .clipped()
    }
}

// MARK: - 缩略图视图

struct ThemePreviewView: View {
    let theme: ThemeConfig
    let wallpaperKey: String
    let uiMode: MainUIMode
    let cacheKey: String

    @State private var image: NSImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    Color.secondary.opacity(0.08)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .clipped()
        .task(id: taskKey) {
            let rendered = await ThemeThumbnailRenderer.shared.image(
                theme: theme,
                wallpaperKey: wallpaperKey,
                uiMode: uiMode,
                cacheKey: cacheKey
            )
            guard !Task.isCancelled, let rendered else { return }
            image = rendered
        }
    }

    private var taskKey: String {
        "\(cacheKey)|\(String(describing: theme))|\(uiMode.rawValue)|\(wallpaperKey)"
    }
}

/// 预设主题缩略图 + 名称；已选中的主题显示强调色描边和勾选标记。
struct ThemePresetTile: View {
    let preset: ThemePreset
    let theme: ThemeConfig
    let uiMode: MainUIMode
    let isSelected: Bool
    let onSelect: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    var body: some View {
        let content = Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 6) {
                ThemePreviewView(
                    theme: theme,
                    wallpaperKey: preset.id,
                    uiMode: uiMode,
                    cacheKey: preset.id
                )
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
