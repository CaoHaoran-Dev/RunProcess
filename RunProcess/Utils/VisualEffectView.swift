//
//  VisualEffectView.swift
//  RunProcess
//
//  Created by Haoran on 2026/8/21.
//

import SwiftUI
internal import AppKit

/// 传统毛玻璃视图（macOS 12.4+ 可用）
struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    var isEmphasized: Bool = false

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = isEmphasized
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
        nsView.isEmphasized = isEmphasized
    }
}

/// 自适应背景，根据外观风格渲染
///
/// - `.none`：系统窗口背景色（不透明）
/// - `.frostedGlass`：NSVisualEffectView 毛玻璃
/// - `.liquidGlass`：macOS 26+ 使用 Liquid Glass，否则回退到毛玻璃
struct AdaptiveGlassBackground: View {
    let style: AppearanceStyle
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency {
            Color(NSColor.windowBackgroundColor)
                .cornerRadius(cornerRadius)
        } else {
            switch style {
            case .none:
                Color(NSColor.windowBackgroundColor)
                    .cornerRadius(cornerRadius)
            case .frostedGlass:
                frostedGlass
            case .liquidGlass:
                liquidGlass
            }
        }
    }

    private var frostedGlass: some View {
        VisualEffectView(material: material, blendingMode: blendingMode)
            .cornerRadius(cornerRadius)
    }

    @ViewBuilder
    private var liquidGlass: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            Color.clear
                .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            frostedGlass
        }
        #else
        frostedGlass
        #endif
    }
}

/// 无圆角版本（用于全窗口背景）
struct AdaptiveWindowBackground: View {
    let style: AppearanceStyle
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency {
            Color(NSColor.windowBackgroundColor)
        } else {
            switch style {
            case .none:
                // ⚠️ 纯色模式下让整个窗口有实体背景
                Color(NSColor.windowBackgroundColor)
            case .frostedGlass:
                // ✅ 用 .sidebar / .hudWindow 可见度更高；.underWindowBackground 在部分系统几乎透明
                VisualEffectView(material: .sidebar, blendingMode: .behindWindow, isEmphasized: true)
            case .liquidGlass:
                #if compiler(>=6.2)
                if #available(macOS 26.0, *) {
                    Color.clear
                        .glassEffect(.regular, in: .rect(cornerRadius: 0))
                } else {
                    VisualEffectView(material: .sidebar, blendingMode: .behindWindow, isEmphasized: true)
                }
                #else
                VisualEffectView(material: .sidebar, blendingMode: .behindWindow, isEmphasized: true)
                #endif
            }
        }
    }
}

/// 主题里的窗口背景图：铺满并裁剪，透明度由用户调整。
struct ThemeBackgroundImageLayer: View {
    let url: URL?
    let opacity: Double

    var body: some View {
        if let url, let image = NSImage(contentsOf: url) {
            Color.clear
                .overlay(
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                )
                .clipped()
                .opacity(min(max(opacity, 0), 1))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
