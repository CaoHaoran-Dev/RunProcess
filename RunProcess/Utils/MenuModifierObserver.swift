//
//  MenuModifierObserver.swift
//  RunProcess
//
//  菜单打开期间追踪 Option 键状态，用于在「设置」与「开发与调试」之间切换菜单项。
//

internal import AppKit

final class MenuModifierObserver {

    private weak var model: StatusMenuModel?
    private var tokens: [NSObjectProtocol] = []
    private var timer: Timer?
    private var trackingDepth = 0

    init(model: StatusMenuModel) {
        self.model = model
        let center = NotificationCenter.default
        tokens.append(center.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.beginTracking()
        })
        tokens.append(center.addObserver(
            forName: NSMenu.didEndTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.endTracking()
        })
    }

    deinit {
        timer?.invalidate()
        tokens.forEach(NotificationCenter.default.removeObserver)
    }

    private func beginTracking() {
        trackingDepth += 1
        sync()
        startTimerIfNeeded()
    }

    private func endTracking() {
        trackingDepth = max(0, trackingDepth - 1)
        if trackingDepth == 0 {
            timer?.invalidate()
            timer = nil
            sync()
        }
    }

    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.sync()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func sync() {
        let held = NSEvent.modifierFlags.contains(.option)
        guard let model, model.optionHeld != held else { return }
        model.optionHeld = held
    }
}
