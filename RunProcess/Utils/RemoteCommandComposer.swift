//
//  RemoteCommandComposer.swift
//  RunProcess
//
//  远程 root 执行的命令在客户端拼好，再作为普通命令内容发给服务端执行。
//  服务端只负责鉴权/超时/取消，不再自己拼 AppleScript。
//

import Foundation

nonisolated enum RemoteCommandComposer {

    /// 把任意命令包装成“远端弹出管理员授权后执行”的 AppleScript 调用。
    ///
    /// 命令先 base64 编码，AppleScript 字符串里只出现 base64 字符，
    /// 彻底避开引号/换行/反斜杠/`$()` 的转义问题。远端 `do shell script`
    /// 以 root 运行 `base64 -D | zsh -l -s`。
    private static let prefix = "/usr/bin/osascript -e 'do shell script \"printf %s "
    private static let suffix = " | /usr/bin/base64 -D | /bin/zsh -l -s\" with administrator privileges'"

    static func rootCommand(_ command: String) -> String {
        let encoded = Data(command.utf8).base64EncodedString()
        return prefix + encoded + suffix
    }

    /// 从客户端拼好的 root 命令里还原用户真正要求执行的命令。
    /// 被控端只信这个解码结果；防止客户端把违禁命令藏在 base64 里、
    /// 再用一个干净的 validationCommand 绕过违禁词。
    static func rootPayload(in wrapped: String) -> String? {
        guard wrapped.hasPrefix(prefix), wrapped.hasSuffix(suffix) else { return nil }
        let start = wrapped.index(wrapped.startIndex, offsetBy: prefix.count)
        let end = wrapped.index(wrapped.endIndex, offsetBy: -suffix.count)
        let encoded = String(wrapped[start..<end])
        guard let data = Data(base64Encoded: encoded),
              let command = String(data: data, encoding: .utf8) else { return nil }
        return command
    }
}
