//
//  StatusMenuView.swift
//  RunProcess
//
//  MenuBarExtra 的状态栏菜单，以及打开 SwiftUI Scene 窗口的桥接。
//

import SwiftUI
import Combine
internal import AppKit

/// Scene 窗口的 id，`MenuBarExtra` 和 AppDelegate 共用。
enum WindowID {
    static let settings = "settings"
    static let help = "help"
    static let developer = "developer"
}

extension Notification.Name {
    /// 从 AppDelegate / 全局快捷键请求打开某个 Scene 窗口。
    /// 由常驻的 MenuBarExtra 标签和主窗口接收，避免依赖 onAppear 注入时机。
    static let runProcessOpenWindow = Notification.Name("RunProcess.openWindow")
}

/// 状态栏菜单里会变的部分（Bonjour 发现结果）。
final class StatusMenuModel: ObservableObject {
    @Published var discoveredHosts: [String] = []
    @Published var discoveryTimedOut = false
    @Published var pairedHosts: [RemoteHost] = []
    @Published var activeRemoteHostId: String?
    /// 菜单打开期间是否按住了 Option 键。
    @Published var optionHeld = false
}

// MARK: - 状态栏图标

/// 常驻的状态栏图标，同时接收 AppDelegate 发来的打开 Scene 窗口请求。
struct MenuBarExtraLabel: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image("MenuBarIcon")
            .renderingMode(.template)
            .accessibilityLabel(Text("RunProcess"))
            .onReceive(NotificationCenter.default.publisher(for: .runProcessOpenWindow)) { note in
                guard let id = note.object as? String else { return }
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: id)
            }
    }
}

// MARK: - 菜单内容

struct StatusMenuView: View {
    @ObservedObject var model: StatusMenuModel
    let app: AppDelegate

    var body: some View {
        Group {
        Button {
            app.newWindow()
        } label: {
            Label(NSLocalizedString("menu.new.window", comment: ""),
                  systemImage: "plus.rectangle.on.rectangle")
        }
        .keyboardShortcut("n", modifiers: .command)

        Button {
            app.toggleWindow()
        } label: {
            Label(NSLocalizedString("menu.toggle.window", comment: ""),
                  systemImage: "macwindow")
        }

        Divider()

        Menu {
            Button {
                app.selectRemoteHost(id: nil)
            } label: {
                Label(NSLocalizedString("menu.remote.local", comment: ""),
                      systemImage: model.activeRemoteHostId == nil ? "checkmark" : "desktopcomputer")
            }

            if !model.pairedHosts.isEmpty {
                Divider()
                ForEach(model.pairedHosts) { host in
                    Button {
                        app.selectRemoteHost(id: host.id)
                    } label: {
                        Label(host.name,
                              systemImage: model.activeRemoteHostId == host.id ? "checkmark" : "server.rack")
                    }
                }
            }

            Divider()

            if model.discoveredHosts.isEmpty {
                if model.discoveryTimedOut {
                    // 菜单里裸 Text/Label 不一定会渲染，用禁用的 Button 才显示成灰色项。
                    Button {} label: {
                        Label(NSLocalizedString("menu.remote.none", comment: ""),
                              systemImage: "exclamationmark.magnifyingglass")
                    }
                    .disabled(true)
                } else {
                    Button {} label: {
                        Label(NSLocalizedString("menu.remote.searching", comment: ""),
                              systemImage: "hourglass")
                    }
                    .disabled(true)
                }
            } else {
                Button {} label: {
                    Label(NSLocalizedString("menu.remote.discovered", comment: ""),
                          systemImage: "wifi")
                }
                .disabled(true)

                ForEach(model.discoveredHosts, id: \.self) { name in
                    Button {
                        app.connectToDiscoveredHost(named: name)
                    } label: {
                        Label(name, systemImage: "wifi")
                    }
                }
            }

            Divider()

            // 无论当前有没有设备，都可以手动重扫一次。
            Button {
                // 先把菜单状态改成「正在搜索」，再真正重启发现。
                model.discoveredHosts = []
                model.discoveryTimedOut = false
                app.refreshRemoteDiscovery()
            } label: {
                Label(NSLocalizedString("menu.remote.refresh", comment: ""),
                      systemImage: "arrow.clockwise")
            }
        } label: {
            Label(NSLocalizedString("menu.remote.title", comment: ""),
                  systemImage: "network")
        }

        Button {
            app.openHistory()
        } label: {
            Label(NSLocalizedString("menu.history", comment: ""),
                  systemImage: "clock.arrow.circlepath")
        }
        .keyboardShortcut("h", modifiers: .command)

        Button {
            if model.optionHeld {
                app.openDeveloperSettings()
            } else {
                app.openSettings()
            }
        } label: {
            Label(
                NSLocalizedString(model.optionHeld ? "menu.developer" : "menu.settings", comment: ""),
                systemImage: model.optionHeld ? "wrench.and.screwdriver" : "gear"
            )
        }
        .keyboardShortcut(",", modifiers: .command)

        Button(NSLocalizedString("menu.clear.history", comment: "")) {
            app.clearHistory()
        }

        Divider()

        Button(NSLocalizedString("menu.check.updates", comment: "")) {
            app.checkForUpdates()
        }
        .keyboardShortcut("u", modifiers: .command)

        Divider()

        Button(NSLocalizedString("menu.help", comment: "")) {
            app.openHelp()
        }
        .keyboardShortcut("/", modifiers: .command)

        Button(NSLocalizedString("menu.about", comment: "")) {
            app.openAbout()
        }

        Button(NSLocalizedString("menu.quit", comment: "")) {
            app.quitApp()
        }
        .keyboardShortcut("q", modifiers: .command)
        }
        // 与主流开源菜单栏应用一致：原生菜单里统一使用单色模板 SF Symbols，
        // 并显式要求图标与标题一起显示（macOS 27+ 菜单图标需要）。
        .labelStyle(.titleAndIcon)
    }
}
