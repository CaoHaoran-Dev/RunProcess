//
//  RemoteDebugLog.swift
//  RunProcess
//
//  仅 DEBUG 使用的远程链路诊断日志。写入临时目录，便于集成测试排查。
//

import Foundation

nonisolated enum RemoteDebugLog {
    private static let lock = NSLock()
    private static let url = URL(fileURLWithPath: "/tmp/runprocess-remote-debug.log")

    /// 调试页用于定位 DEBUG 调试日志。
    static var fileURL: URL { url }

    static func write(_ message: String) {
        #if DEBUG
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
        #endif
    }

    static func reset() {
        #if DEBUG
        lock.lock()
        try? FileManager.default.removeItem(at: url)
        lock.unlock()
        #endif
    }
}
