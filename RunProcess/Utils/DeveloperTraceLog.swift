//
//  DeveloperTraceLog.swift
//  RunProcess
//
//  开发与调试阶段的元数据追踪。写入临时目录，默认关闭，不记录命令正文或输出内容。
//

import Foundation

nonisolated enum DeveloperTraceLog {
    private static let lock = NSLock()
    private static let url = URL(fileURLWithPath: "/tmp/runprocess-developer-trace.log")

    static var fileURL: URL { url }

    private static func isEnabled(_ category: DeveloperTraceCategory) -> Bool {
        let key = AppEnvironment.userDefaultsKeyPrefix + category.rawValue
        return UserDefaults.standard.bool(forKey: key)
    }

    static func record(_ category: DeveloperTraceCategory, _ message: String) {
        guard isEnabled(category) else { return }
        lock.lock()
        defer { lock.unlock() }
        let line = "\(Date().timeIntervalSince1970) [\(category.rawValue)] \(message)\n"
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
