//
//  SuggestionPanel.swift
//  RunProcess
//
//  Created by Haoran on 2026/8/21.
//

import SwiftUI

/// 每个窗口一个实例，由 `CommandViewModel` 持有。
/// 之前是全局单例，多窗口时面板会跟着最后一次请求的窗口跑。
class SuggestionPanel {

    private var panel: NSPanel?
    private var hostingController: NSHostingController<SuggestionPanelContent>?
    private weak var parentWindow: NSWindow?

    init() {}

    func show(with viewModel: CommandViewModel) {
        guard let positioningView = viewModel.positioningView,
              let window = positioningView.window else { return }
        self.parentWindow = window

        if let panel = panel, panel.isVisible {
            updateContent(viewModel)
            return
        }

        let contentView = SuggestionPanelContent(viewModel: viewModel)
        hostingController = NSHostingController(rootView: contentView)

        panel = NSPanel(contentViewController: hostingController!)
        panel?.styleMask = [.nonactivatingPanel, .fullSizeContentView]
        panel?.isFloatingPanel = true
        panel?.level = .floating
        panel?.hasShadow = true
        panel?.isOpaque = false
        panel?.backgroundColor = .clear
        panel?.titlebarAppearsTransparent = true
        panel?.titleVisibility = .hidden

        let size = calculatePanelSize(for: viewModel.suggestions)
        panel?.setContentSize(size)

        if let panel = panel {
            window.addChildWindow(panel, ordered: .above)
            DispatchQueue.main.async {
                self.positionPanel(relativeTo: positioningView)
            }
        }
        panel?.orderFront(nil)
    }

    func updateContent(_ viewModel: CommandViewModel) {
        hostingController?.rootView = SuggestionPanelContent(viewModel: viewModel)
        panel?.setContentSize(calculatePanelSize(for: viewModel.suggestions))
        if let view = viewModel.positioningView { positionPanel(relativeTo: view) }
    }

    func hide() {
        guard let panel = panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        // 断开引用：hostingController → rootView → viewModel → panel 是环，
        // 不清掉的话窗口关掉后 ViewModel 也不会释放。
        self.panel = nil
        self.hostingController = nil
        parentWindow = nil
    }

    func isVisible() -> Bool { panel?.isVisible ?? false }

    private func positionPanel(relativeTo view: NSView) {
        guard let panel = panel, let window = view.window else { return }
        let viewRectInWindow = view.convert(view.bounds, to: nil)
        let windowRect = window.frame
        let contentRect = window.contentLayoutRect
        let titleBarHeight = window.frame.height - contentRect.height

        let x = windowRect.origin.x + viewRectInWindow.minX
        let y = windowRect.origin.y + viewRectInWindow.minY - panel.frame.height - 4 - titleBarHeight
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func calculatePanelSize(for suggestions: [Suggestion]) -> NSSize {
        let width: CGFloat = 480
        let rowHeight: CGFloat = 38
        let headerHeight: CGFloat = 32
        let padding: CGFloat = 12
        let visible = min(suggestions.count, 5)
        let height = headerHeight + CGFloat(visible) * rowHeight + padding
        return NSSize(width: width, height: max(height, 60))
    }
}

struct SuggestionPanelContent: View {
    @ObservedObject var viewModel: CommandViewModel
    @ObservedObject private var themeStore = ThemeStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                Text("\(viewModel.selectedIndex + 1)/\(viewModel.suggestions.count)")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary.opacity(0.6))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Color(NSColor.controlBackgroundColor).opacity(0.3))

            Divider()

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(viewModel.suggestions.enumerated()), id: \.element.id) { index, suggestion in
                        SuggestionRow(suggestion: suggestion, isSelected: index == viewModel.selectedIndex)
                            .onTapGesture {
                                viewModel.selectedIndex = index
                                viewModel.confirmSelection()
                            }
                            .onHover { if $0 { viewModel.selectedIndex = index } }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
        }
        .frame(width: 480)
        .background(
            AdaptiveGlassBackground(
                style: themeStore.theme.effectiveMaterial,
                material: .hudWindow,
                blendingMode: .behindWindow,
                cornerRadius: 10
            )
            .shadow(color: .black.opacity(0.2), radius: 10, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.primary.opacity(0.1), lineWidth: 0.5)
        )
    }
}
