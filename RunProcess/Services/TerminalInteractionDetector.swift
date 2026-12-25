//
//  TerminalInteractionDetector.swift
//  RunProcess
//
//  运行时检测命令输出里是否出现终端控制序列（光标移动、清屏、备用屏幕、
//  隐藏光标、终端查询、非 SGR 的 CSI 等）。
//  不依赖 CLI 白名单，用于把小众 TUI / 交互式 CLI 自动切到 PTY 终端视图。
//

import Foundation

nonisolated final class TerminalInteractionDetector: @unchecked Sendable {
    private enum ParseState {
        case ground
        case escape
        case csi
        case osc
        case oscEscape
        case charset
        case skipNext
    }

    private var state: ParseState = .ground
    private var csiBuffer = ""
    private var buffer = Data()
    private let maxBufferSize = 4 * 1024 * 1024

    private(set) var isInteractive = false

    /// 喂入一块输出；首次检测到终端控制序列时返回 true。
    func feed(_ data: Data) -> Bool {
        buffer.append(data)
        if buffer.count > maxBufferSize {
            buffer.removeFirst(buffer.count - maxBufferSize / 2)
        }
        if isInteractive { return false }

        for byte in data {
            process(byte)
            if isInteractive { return true }
        }
        return false
    }

    /// 取出并清空检测期间缓存的所有原始输出。
    func takeBufferedData() -> Data {
        let data = buffer
        buffer.removeAll(keepingCapacity: false)
        return data
    }

    private func process(_ byte: UInt8) {
        switch state {
        case .ground:
            if byte == 0x1B {
                state = .escape
            } else if byte == 0x9B {
                csiBuffer = ""
                state = .csi
            }

        case .escape:
            switch byte {
            case 0x5B: // [
                csiBuffer = ""
                state = .csi
            case 0x5D: // ]
                state = .osc
            case 0x28, 0x29, 0x2A, 0x2B: // ( ) * +
                state = .charset
            case 0x23: // #
                state = .skipNext
            case 0x3D, 0x3E, 0x37, 0x38, 0x4D, 0x44, 0x45, 0x63, 0x5A:
                markInteractive()
            default:
                state = .ground
            }

        case .csi:
            if byte >= 0x40 && byte <= 0x7E {
                let final = Character(UnicodeScalar(byte))
                csiBuffer = ""
                state = .ground
                // SGR 颜色/样式只是普通彩色输出；其余 CSI 都是终端控制。
                if final != "m" {
                    markInteractive()
                }
            } else {
                csiBuffer.append(Character(UnicodeScalar(byte)))
            }

        case .osc:
            if byte == 0x07 {
                state = .ground
            } else if byte == 0x1B {
                state = .oscEscape
            }

        case .oscEscape:
            if byte == 0x5C {
                state = .ground
            } else if byte != 0x1B {
                state = .osc
            }

        case .charset:
            if byte == 0x30 { // DEC special graphics
                markInteractive()
            } else {
                state = .ground
            }

        case .skipNext:
            state = .ground
        }
    }

    private func markInteractive() {
        isInteractive = true
        state = .ground
        csiBuffer = ""
    }
}
