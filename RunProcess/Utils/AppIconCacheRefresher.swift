//
//  AppIconCacheRefresher.swift
//  RunProcess
//
//  修复：App 在 3.6.3 换过图标之后，系统通知（配对码）仍然显示白板占位图标。
//
//  macOS 的 IconServices 按 bundle identifier 缓存图标位图，而且 LaunchServices
//  里还可能残留多个指向旧构建的同 id 记录。通知中心按 bundle id 解析图标时
//  会命中旧缓存 / 失效记录，得到通用占位图标。
//
//  图标资源内容变化（含升级后第一次运行）时，重新登记当前 App bundle、清掉
//  用户级 IconServices 索引并重启图标 / 通知相关进程，让系统重新读取图标。
//

import Foundation
import CryptoKit

nonisolated enum AppIconCacheRefresher {
    private static let hashDefaultsKey = "appIcon.cacheHash.v1"
    private static let queue = DispatchQueue(label: "com.runprocess.app-icon-cache", qos: .utility)

    /// 在 applicationDidFinishLaunching 里调用一次。
    /// 不阻塞启动；XCTest 托管时不要碰系统缓存。
    /// 注意：Debug 构建也定义了 RUNPROCESS_TEST，不能用 AppEnvironment.isTest 判断。
    static func refreshIfNeeded() {
        guard !isRunningUnderXCTest else { return }
        guard let bundleURL = bundledAppURL(), let iconURL = bundledIconURL() else { return }
        let bundlePath = bundleURL.path

        queue.async {
            // 每次启动都重新登记当前构建，避免 LaunchServices 继续拿旧的
            // DerivedData / 已删除副本上的记录来解析通知图标。
            registerWithLaunchServices(bundlePath: bundlePath)

            guard let data = try? Data(contentsOf: iconURL) else { return }
            let hash = SHA256.hash(data: data)
                .map { String(format: "%02x", $0) }
                .joined()

            let saved = UserDefaults.standard.string(forKey: hashDefaultsKey)
            guard saved != hash else { return }

            refreshIconServicesCache()
            UserDefaults.standard.set(hash, forKey: hashDefaultsKey)
        }
    }

    private static var isRunningUnderXCTest: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    // MARK: - 定位

    private static func bundledAppURL() -> URL? {
        let url = Bundle.main.bundleURL
        return url.pathExtension == "app" ? url : nil
    }

    private static func bundledIconURL() -> URL? {
        if let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") as? String {
            let base = (name as NSString).deletingPathExtension
            if let url = Bundle.main.url(forResource: base, withExtension: "icns") {
                return url
            }
        }
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns") {
            return url
        }
        guard let resources = Bundle.main.resourceURL,
              let urls = try? FileManager.default.contentsOfDirectory(
                  at: resources,
                  includingPropertiesForKeys: nil
              ) else { return nil }
        return urls.first { $0.pathExtension.lowercased() == "icns" }
    }

    // MARK: - 刷新

    private static func registerWithLaunchServices(bundlePath: String) {
        run(
            launchPath: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister",
            arguments: ["-f", bundlePath]
        )
    }

    private static func refreshIconServicesCache() {
        // 用户级缓存目录：NSTemporaryDirectory() 的兄弟目录 C/。
        let cacheDirectory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .deletingLastPathComponent()
            .appendingPathComponent("C", isDirectory: true)
        let storeIndex = cacheDirectory
            .appendingPathComponent("com.apple.iconservices", isDirectory: true)
            .appendingPathComponent("store.index")

        try? FileManager.default.removeItem(at: storeIndex)

        // 重启图标代理和通知中心，让它们丢掉内存里的旧图标并重建缓存。
        for name in ["iconservicesagent", "NotificationCenter"] {
            run(launchPath: "/usr/bin/killall", arguments: [name])
        }
    }

    private static func run(launchPath: String, arguments: [String]) {
        guard FileManager.default.isExecutableFile(atPath: launchPath) else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            print("⚠️ Failed to refresh notification icon cache: \(error)")
        }
    }
}
