//
//  RemoteAuditLog.swift
//  RunProcess
//
//  被控端远程执行审计。记录谁、何时、从哪、执行了什么、退出码和耗时。
//

import Foundation

nonisolated struct RemoteAuditEntry: Codable, Identifiable {
    let id: String
    let date: Date
    let clientId: String
    let deviceName: String
    let ip: String
    let kind: String
    let command: String
    var exitCode: Int?
    var duration: TimeInterval?
    var cancelled: Bool = false
    var truncated: Bool = false
}

nonisolated final class RemoteAuditLog: @unchecked Sendable {
    static let shared = RemoteAuditLog()

    private let fileURL: URL
    private let lock = NSLock()
    private let maxBytes = 2 * 1024 * 1024   // 2 MB，超出后只保留最近一半

    /// 调试页用于定位审计日志文件。
    var logFileURL: URL { fileURL }

    private init() {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent(AppEnvironment.appSupportFolderName)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("remote_audit.jsonl")
    }

    func record(_ entry: RemoteAuditEntry) {
        lock.lock()
        defer { lock.unlock() }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entry),
              var line = String(data: data, encoding: .utf8) else { return }
        line += "\n"

        if let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
           let size = attrs[.size] as? Int,
           size > maxBytes {
            trimLocked()
        }

        if FileManager.default.fileExists(atPath: fileURL.path),
           let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
        } else {
            try? Data(line.utf8).write(to: fileURL, options: .atomic)
        }
    }

    func entries(limit: Int = 100) -> [RemoteAuditEntry] {
        lock.lock()
        defer { lock.unlock() }

        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        return lines.suffix(max(0, limit)).compactMap {
            try? decoder.decode(RemoteAuditEntry.self, from: Data($0.utf8))
        }.reversed()
    }

    func clear() {
        lock.lock()
        try? FileManager.default.removeItem(at: fileURL)
        lock.unlock()
    }

    private func trimLocked() {
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        let keep = lines.suffix(max(1, lines.count / 2))
        let joined = keep.joined(separator: "\n") + "\n"
        try? Data(joined.utf8).write(to: fileURL, options: .atomic)
    }
}
