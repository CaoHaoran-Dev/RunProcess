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
}

/// AppKit 菜单/快捷键没法直接调用 SwiftUI 的 `openWindow`。
/// `MenuBarExtra` 的标签始终存在，在这里把 `openWindow` 动作存下来复用。
final class WindowRouter {
    static let shared = WindowRouter()

    private(set) var open: ((String) -> Void)?

    /// 由 MenuBarExtra 标签在出现时注入。
    func install(_ open: @escaping (String) -> Void) {
        self.open = open
    }

    func openWindow(_ id: String) {
        open?(id)
    }
}

/// 状态栏菜单里会变的部分（Bonjour 发现结果）。
final class StatusMenuModel: ObservableObject {
    @Published var discoveredHosts: [String] = []
    @Published var discoveryTimedOut = false
    @Published var pairedHosts: [RemoteHost] = []
}

// MARK: - 状态栏图标

/// 常驻的状态栏图标，同时负责把 `openWindow` 注入 `WindowRouter`。
struct MenuBarExtraLabel: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(systemName: "bolt.fill")
            .renderingMode(.template)
            .accessibilityLabel(Text("RunProcess"))
            .onAppear {
                WindowRouter.shared.install { id in
                    openWindow(id: id)
                }
            }
    }
}

// MARK: - 菜单内容

struct StatusMenuView: View {
    @ObservedObject var model: StatusMenuModel
    let app: AppDelegate

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(NSLocalizedString("menu.new.window", comment: "")) {
            app.newWindow()
        }
        .keyboardShortcut("n", modifiers: .command)

        Button(NSLocalizedString("menu.toggle.window", comment: "")) {
            app.toggleWindow()
        }

        Divider()

        Menu {
            Button {
                app.selectRemoteHost(id: nil)
            } label: {
                Label(NSLocalizedString("menu.remote.local", comment: ""),
                      systemImage: "desktopcomputer")
            }

            if !model.pairedHosts.isEmpty {
                Divider()
                ForEach(model.pairedHosts) { host in
                    Button {
                        app.selectRemoteHost(id: host.id)
                    } label: {
                        Label(host.name, systemImage: "server.rack")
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

        Button(NSLocalizedString("menu.history", comment: "")) {
            app.openHistory()
        }
        .keyboardShortcut("h", modifiers: .command)

        Button(NSLocalizedString("menu.settings", comment: "")) {
            openWindow(id: WindowID.settings)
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
            openWindow(id: WindowID.help)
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
}
