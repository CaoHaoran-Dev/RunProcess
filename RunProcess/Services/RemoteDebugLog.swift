//
//  RemoteDebugLog.swift
//  RunProcess
//
//  远程链路诊断日志。写入临时目录，便于集成测试排查。
//  Debug 构建默认开启，其他构建可在「开发与调试」中手动开启。
//

import Foundation

nonisolated enum RemoteDebugLog {
    private static let lock = NSLock()
    private static let url = URL(fileURLWithPath: "/tmp/runprocess-remote-debug.log")

    /// 调试页用于定位远程调试日志。
    static var fileURL: URL { url }

    private static var isEnabled: Bool {
        let key = AppEnvironment.userDefaultsKeyPrefix + AppEnvironment.developerRemoteDebugLogKey
        let defaults = UserDefaults.standard
        if defaults.object(forKey: key) == nil {
            return AppEnvironment.isDebug
        }
        return defaults.bool(forKey: key)
    }

    static func write(_ message: String) {
        guard isEnabled else { return }
        lock.lock()
        defer { lock.unlock() }
        let line = "\(Date().timeIntervalSince1970) \(message)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
        } else {
            try? Data(line.utf8).write(to: url, options: .atomic)
        }
    }

    static func reset() {
        lock.lock()
        try? FileManager.default.removeItem(at: url)
        lock.unlock()
    }
}
