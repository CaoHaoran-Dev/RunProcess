//
//  RemoteExecutionEnvironment.swift
//  RunProcess
//
//  被控端执行远程命令时使用的本机环境快照。
//  远程命令属于“本机执行”，因此 shell / 工作目录 / 自定义 PATH 都取
//  被控端自己的设置，而不是控制端的设置。
//

import Foundation

nonisolated struct RemoteExecutionEnvironment: Sendable, Equatable {
    var shellPath: String
    var workingDirectory: String
    var extraPath: String
    var maxTimeout: TimeInterval
    /// 被控端自己的 PTY 设置；请求未显式指定 usePTY 时使用。
    var ptyEnabled: Bool

    static let fallback = RemoteExecutionEnvironment(
        shellPath: "/bin/zsh",
        workingDirectory: NSHomeDirectory(),
        extraPath: "",
        maxTimeout: 3600,
        ptyEnabled: false
    )

    /// 从被控端的设置里取一份快照。必须在 MainActor 上调用。
    @MainActor
    static func current() -> RemoteExecutionEnvironment {
        let shell = AppSettings.resolvedShellPath
        let cwd = AppSettings.resolvedWorkingDirectory
        let extra: String
        if AppSettings.isZshShell && AppSettings.customPathEnabled {
            extra = PathStore.shared.customPathString()
        } else {
            extra = ""
        }
        return RemoteExecutionEnvironment(
            shellPath: shell,
            workingDirectory: cwd,
            extraPath: extra,
            maxTimeout: AppSettings.remoteMaxCommandTimeout,
            ptyEnabled: AppSettings.ptyEnabled
        )
    }

    /// 把命令包成实际交给 shell 的脚本，保留登录 shell 和自定义 PATH。
    func script(for command: String) -> String {
        guard !extraPath.isEmpty else { return command }
        let escaped = extraPath.replacingOccurrences(of: "'", with: "'\\''")
        return "export PATH=\"$PATH:'\(escaped)'\"; \(command)"
    }
}
