//
//  TerminalEmulator.swift
//  RunProcess
//
//  一个只覆盖常见 VT100/xterm 子集的终端屏幕模型，
//  足以渲染 nano、vim 等全屏 TUI 程序的输出。
//

import Foundation
internal import AppKit

struct TerminalStyle: Equatable {
    var fg: NSColor?
    var bg: NSColor?
    var bold = false
    var dim = false
    var italic = false
    var underline = false
    var reverse = false

    static func == (lhs: TerminalStyle, rhs: TerminalStyle) -> Bool {
        lhs.bold == rhs.bold
            && lhs.dim == rhs.dim
            && lhs.italic == rhs.italic
            && lhs.underline == rhs.underline
            && lhs.reverse == rhs.reverse
            && colorEqual(lhs.fg, rhs.fg)
            && colorEqual(lhs.bg, rhs.bg)
    }

    private static func colorEqual(_ a: NSColor?, _ b: NSColor?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (x?, y?): return x.isEqual(y)
        default: return false
        }
    }
}

struct TerminalCell {
    var ch: Character = " "
    var style = TerminalStyle()
    var isContinuation = false
}

final class TerminalEmulator {
    private(set) var cols: Int
    private(set) var rows: Int

    private var grid: [[TerminalCell]]
    private var cursorRow = 0
    private var cursorCol = 0
    private var savedCursorRow = 0
    private var savedCursorCol = 0
    private var scrollTop = 0
    private var scrollBottom: Int
    private var style = TerminalStyle()
    private var cursorVisible = true
    private var autoWrap = true
    private var wrapPending = false
    private var insertMode = false
    private var originMode = false
    private var tabStops: Set<Int>
    private enum TerminalCharset {
        case ascii
        case decSpecialGraphics
    }
    private var g0Charset: TerminalCharset = .ascii
    private var g1Charset: TerminalCharset = .ascii
    private var useG1Charset = false
    private var charsetTarget: UInt8 = 0x28
    private var lastPrinted: (character: Character, width: Int)?

    private(set) var applicationCursorKeys = false
    private(set) var bracketedPasteEnabled = false
    private(set) var applicationKeypad = false
    private(set) var mouseReportingEnabled = false
    var responseHandler: ((Data) -> Void)?

    var cursorPosition: (row: Int, col: Int) {
        (cursorRow, cursorCol)
    }

    // Alternate screen (nano / vim / less)
    private var altActive = false
    private var mainGrid: [[TerminalCell]]?
    private var mainCursorRow = 0
    private var mainCursorCol = 0
    private var mainScrollTop = 0
    private var mainScrollBottom = 0

    private enum ParseState {
        case ground
        case escape
        case csi
        case osc
        case oscEscape
        case charset
        case skipNext
    }
    private var parseState: ParseState = .ground
    private var csiBuffer = ""
    private var utf8Buffer: [UInt8] = []
    private var utf8Expected = 0

    // 默认前景/背景使用系统动态颜色，跟随浅色/深色外观。
    // 普通单元格不写入背景色，让终端区域保持透明底。
    private var defaultFG: NSColor { .labelColor }
    private var defaultBG: NSColor { .textBackgroundColor }

    init(cols: Int = 80, rows: Int = 24) {
        self.cols = max(1, cols)
        self.rows = max(1, rows)
        self.scrollBottom = self.rows - 1
        self.grid = Self.blankGrid(cols: self.cols, rows: self.rows)
        self.tabStops = Set(stride(from: 8, to: max(9, self.cols), by: 8))
    }

    deinit {}

    private static func blankGrid(cols: Int, rows: Int) -> [[TerminalCell]] {
        Array(repeating: Array(repeating: TerminalCell(), count: cols), count: rows)
    }

    // MARK: - 生命周期

    func reset(cols: Int? = nil, rows: Int? = nil) {
        let newCols = max(1, cols ?? self.cols)
        let newRows = max(1, rows ?? self.rows)
        self.cols = newCols
        self.rows = newRows
        grid = Self.blankGrid(cols: newCols, rows: newRows)
        cursorRow = 0
        cursorCol = 0
        savedCursorRow = 0
        savedCursorCol = 0
        scrollTop = 0
        scrollBottom = newRows - 1
        style = TerminalStyle()
        cursorVisible = true
        autoWrap = true
        wrapPending = false
        insertMode = false
        originMode = false
        tabStops = Set(stride(from: 8, to: max(9, newCols), by: 8))
        g0Charset = .ascii
        g1Charset = .ascii
        useG1Charset = false
        lastPrinted = nil
        applicationCursorKeys = false
        bracketedPasteEnabled = false
        applicationKeypad = false
        mouseReportingEnabled = false
        altActive = false
        mainGrid = nil
        parseState = .ground
        csiBuffer = ""
        utf8Buffer = []
        utf8Expected = 0
    }

    func resize(cols newCols: Int, rows newRows: Int) {
        let newCols = max(1, newCols)
        let newRows = max(1, newRows)
        guard newCols != cols || newRows != rows else { return }

        grid = Self.resized(grid, oldCols: cols, oldRows: rows, newCols: newCols, newRows: newRows)
        if let saved = mainGrid {
            mainGrid = Self.resized(saved, oldCols: cols, oldRows: rows, newCols: newCols, newRows: newRows)
        }
        cols = newCols
        rows = newRows
        scrollTop = 0
        scrollBottom = newRows - 1
        cursorRow = min(cursorRow, newRows - 1)
        cursorCol = min(cursorCol, newCols - 1)
        wrapPending = false
        tabStops = Set(stride(from: 8, to: max(9, newCols), by: 8))
    }

    private static func resized(_ old: [[TerminalCell]],
                                oldCols: Int,
                                oldRows: Int,
                                newCols: Int,
                                newRows: Int) -> [[TerminalCell]] {
        var new = blankGrid(cols: newCols, rows: newRows)
        let copyRows = min(oldRows, newRows)
        let copyCols = min(oldCols, newCols)
        for r in 0..<copyRows {
            for c in 0..<copyCols {
                new[r][c] = old[r][c]
            }
        }
        return new
    }

    // MARK: - Feed

    func feed(_ data: Data) {
        for byte in data {
            process(byte)
        }
    }

    private func process(_ byte: UInt8) {
        switch parseState {
        case .ground:
            ground(byte)
        case .escape:
            escape(byte)
        case .csi:
            if byte >= 0x40 && byte <= 0x7E {
                let finalChar = Character(UnicodeScalar(byte))
                let buffer = csiBuffer
                csiBuffer = ""
                parseState = .ground
                handleCSI(final: finalChar, parameters: buffer)
            } else {
                csiBuffer.append(Character(UnicodeScalar(byte)))
            }
        case .osc:
            if byte == 0x07 {
                parseState = .ground
            } else if byte == 0x1B {
                parseState = .oscEscape
            }
        case .oscEscape:
            if byte == 0x5C {
                parseState = .ground
            } else if byte != 0x1B {
                parseState = .osc
            }
        case .charset:
            let target = charsetTarget
            let charset: TerminalCharset = (byte == 0x30) ? .decSpecialGraphics : .ascii
            parseState = .ground
            switch target {
            case 0x28: g0Charset = charset
            case 0x29: g1Charset = charset
            default: break
            }
        case .skipNext:
            parseState = .ground
        }
    }

    private func ground(_ byte: UInt8) {
        if byte == 0x1B {
            utf8Buffer = []
            utf8Expected = 0
            parseState = .escape
            return
        }

        if byte >= 0x80 {
            handleUTF8(byte)
            return
        }

        switch byte {
        case 0x0A: // LF
            wrapPending = false
            lineFeed()
        case 0x0B, 0x0C: // VT / FF
            wrapPending = false
            lineFeed()
        case 0x0D: // CR
            wrapPending = false
            cursorCol = 0
        case 0x08: // BS
            wrapPending = false
            if cursorCol > 0 { cursorCol -= 1 }
        case 0x09: // TAB
            wrapPending = false
            let candidates = tabStops.filter { $0 > cursorCol }.sorted()
            let next = min(cols - 1, candidates.first ?? (cols - 1))
            cursorCol = next
        case 0x0E: // SO -> G1
            useG1Charset = true
        case 0x0F: // SI -> G0
            useG1Charset = false
        case 0x07, 0x00, 0x7F:
            break
        default:
            if byte >= 0x20 {
                put(Character(UnicodeScalar(byte)))
            }
        }
    }

    private func handleUTF8(_ byte: UInt8) {
        if utf8Buffer.isEmpty {
            switch byte {
            case 0xC2...0xDF: utf8Expected = 2
            case 0xE0...0xEF: utf8Expected = 3
            case 0xF0...0xF4: utf8Expected = 4
            default:
                put(Character(UnicodeScalar(0xFFFD)!))
                return
            }
            utf8Buffer = [byte]
        } else {
            guard byte >= 0x80 && byte <= 0xBF else {
                utf8Buffer = []
                utf8Expected = 0
                put(Character(UnicodeScalar(0xFFFD)!))
                return
            }
            utf8Buffer.append(byte)
        }

        if utf8Buffer.count == utf8Expected {
            if let str = String(bytes: utf8Buffer, encoding: .utf8), let ch = str.first {
                put(ch)
            } else {
                put(Character(UnicodeScalar(0xFFFD)!))
            }
            utf8Buffer = []
            utf8Expected = 0
        }
    }

    // MARK: - Escape / CSI

    private func escape(_ byte: UInt8) {
        parseState = .ground
        switch byte {
        case 0x5B: // [
            csiBuffer = ""
            parseState = .csi
        case 0x5D: // ]
            parseState = .osc
        case 0x28, 0x29, 0x2A, 0x2B: // ( ) * +
            charsetTarget = byte
            parseState = .charset
        case 0x23: // # DECALN / line attributes, consume next byte
            parseState = .skipNext
        case 0x3D: // = application keypad
            applicationKeypad = true
        case 0x3E: // > normal keypad
            applicationKeypad = false
        case 0x48: // H set tab stop
            tabStops.insert(cursorCol)
        case 0x37: // 7
            saveCursor()
        case 0x38: // 8
            restoreCursor()
        case 0x4D: // M reverse index
            reverseIndex()
        case 0x44: // D index
            lineFeed()
        case 0x45: // E next line
            cursorCol = 0
            lineFeed()
        case 0x63: // c reset
            reset(cols: cols, rows: rows)
        case 0x5A: // Z identify terminal (DECID)
            respond("\u{1B}[?1;2c")
        default:
            break
        }
    }

    private func handleCSI(final: Character, parameters buffer: String) {
        wrapPending = false
        var privateMode = false
        var prefix: Character?
        var body = buffer
        if let first = body.first, first == "?" || first == ">" || first == "=" {
            privateMode = first == "?"
            prefix = first
            body.removeFirst()
        }
        let values: [Int] = body
            .split(separator: ";", omittingEmptySubsequences: false)
            .map { part in
                Int(part.trimmingCharacters(in: CharacterSet(charactersIn: ":"))) ?? 0
            }
        let p0 = values.first ?? 0
        let p1 = values.count > 1 ? values[1] : 0

        switch final {
        case "A": moveRow(-max(1, p0))
        case "B": moveRow(max(1, p0))
        case "C": moveCol(max(1, p0))
        case "D": moveCol(-max(1, p0))
        case "E":
            moveRow(max(1, p0))
            cursorCol = 0
        case "F":
            moveRow(-max(1, p0))
            cursorCol = 0
        case "G":
            cursorCol = clamp(max(1, p0) - 1, 0, cols - 1)
        case "d":
            if originMode {
                cursorRow = clamp(scrollTop + max(1, p0) - 1, scrollTop, scrollBottom)
            } else {
                cursorRow = clamp(max(1, p0) - 1, 0, rows - 1)
            }
        case "H", "f":
            if originMode {
                cursorRow = clamp(scrollTop + max(1, p0) - 1, scrollTop, scrollBottom)
            } else {
                cursorRow = clamp(max(1, p0) - 1, 0, rows - 1)
            }
            cursorCol = clamp(max(1, p1) - 1, 0, cols - 1)
        case "J":
            eraseDisplay(p0)
        case "K":
            eraseLine(p0)
        case "L":
            insertLines(max(1, p0))
        case "M":
            deleteLines(max(1, p0))
        case "P":
            deleteChars(max(1, p0))
        case "@":
            insertChars(max(1, p0))
        case "S":
            scrollUp(max(1, p0))
        case "T":
            scrollDown(max(1, p0))
        case "X":
            eraseChars(max(1, p0))
        case "m":
            applySGR(values)
        case "s":
            saveCursor()
        case "u":
            restoreCursor()
        case "r":
            let top = max(1, values.first ?? 1) - 1
            let bottomRaw = values.count > 1 ? values[1] : 0
            let bottom = (bottomRaw > 0 ? bottomRaw : rows) - 1
            if top < bottom && bottom < rows {
                scrollTop = top
                scrollBottom = bottom
            } else {
                scrollTop = 0
                scrollBottom = rows - 1
            }
            cursorRow = originMode ? scrollTop : 0
            cursorCol = 0
        case "h", "l":
            let enable = final == "h"
            if privateMode {
                setModes(values, enable: enable)
            } else {
                setAnsiModes(values, enable: enable)
            }
        case "b":
            if let last = lastPrinted {
                for _ in 0..<max(1, p0) {
                    put(last.character, widthOverride: last.width, recordLast: false)
                }
            }
        case "g":
            switch p0 {
            case 0: tabStops.remove(cursorCol)
            case 3: tabStops.removeAll()
            default: break
            }
        case "n":
            if p0 == 5 {
                respond("\u{1B}[0n")
            } else if p0 == 6 {
                respond("\u{1B}[\(cursorRow + (originMode ? -scrollTop : 0) + 1);\(cursorCol + 1)R")
            }
        case "c":
            if prefix == ">" {
                respond("\u{1B}[>0;276;0c")
            } else if prefix == nil {
                respond("\u{1B}[?1;2c")
            }
        case "t":
            if p0 == 14 {
                respond("\u{1B}[4;\(rows * 16);\(cols * 8)t")
            } else if p0 == 18 {
                respond("\u{1B}[8;\(rows);\(cols)t")
            }
        default:
            break
        }
    }

    private func setModes(_ values: [Int], enable: Bool) {
        for value in values {
            switch value {
            case 1:
                applicationCursorKeys = enable
            case 7:
                autoWrap = enable
            case 25:
                cursorVisible = enable
            case 6:
                originMode = enable
                cursorRow = originMode ? scrollTop : 0
                cursorCol = 0
            case 1000, 1002, 1003, 1005, 1006, 1015:
                mouseReportingEnabled = enable
            case 2004:
                bracketedPasteEnabled = enable
            case 47, 1047, 1049:
                if enable {
                    enterAlternateScreen()
                } else {
                    leaveAlternateScreen()
                }
            default:
                break
            }
        }
    }

    private func setAnsiModes(_ values: [Int], enable: Bool) {
        for value in values {
            switch value {
            case 4:
                insertMode = enable
            default:
                break
            }
        }
    }

    private func enterAlternateScreen() {
        guard !altActive else { return }
        altActive = true
        mainGrid = grid
        mainCursorRow = cursorRow
        mainCursorCol = cursorCol
        mainScrollTop = scrollTop
        mainScrollBottom = scrollBottom
        grid = Self.blankGrid(cols: cols, rows: rows)
        cursorRow = 0
        cursorCol = 0
        scrollTop = 0
        scrollBottom = rows - 1
        style = TerminalStyle()
    }

    private func leaveAlternateScreen() {
        guard altActive else { return }
        altActive = false
        if let mainGrid {
            grid = mainGrid
            cursorRow = clamp(mainCursorRow, 0, rows - 1)
            cursorCol = clamp(mainCursorCol, 0, cols - 1)
            scrollTop = mainScrollTop
            scrollBottom = mainScrollBottom
        }
        mainGrid = nil
        style = TerminalStyle()
        cursorVisible = true
    }

    // MARK: - 光标 / 打印

    private static let decSpecialMap: [Character: Character] = [
        "`": "◆", "a": "▒", "b": "␉", "c": "␌", "d": "␍", "e": "␊", "f": "°",
        "g": "±", "h": "␤", "i": "␋", "j": "┘", "k": "┐", "l": "┌", "m": "└",
        "n": "┼", "o": "⎺", "p": "⎻", "q": "─", "r": "⎼", "s": "⎽", "t": "├",
        "u": "┤", "v": "┴", "w": "┬", "x": "│", "y": "≤", "z": "≥", "{": "π",
        "|": "≠", "}": "£", "~": "·"
    ]

    private func mapped(_ ch: Character) -> Character {
        let charset = useG1Charset ? g1Charset : g0Charset
        guard charset == .decSpecialGraphics else { return ch }
        return Self.decSpecialMap[ch] ?? ch
    }

    private func characterWidth(_ ch: Character) -> Int {
        guard let scalar = ch.unicodeScalars.first else { return 1 }
        let value = scalar.value
        if value == 0 { return 0 }
        if value < 0x20 || (value >= 0x7F && value < 0xA0) { return 0 }
        if (value >= 0x0300 && value <= 0x036F)
            || (value >= 0x1AB0 && value <= 0x1AFF)
            || (value >= 0x1DC0 && value <= 0x1DFF)
            || (value >= 0x20D0 && value <= 0x20FF)
            || (value >= 0xFE00 && value <= 0xFE0F)
            || (value >= 0xFE20 && value <= 0xFE2F)
            || (value >= 0x200B && value <= 0x200F)
            || value == 0x2060 {
            return 0
        }
        if (value >= 0x1100 && value <= 0x115F)
            || (value >= 0x2329 && value <= 0x232A)
            || (value >= 0x2E80 && value <= 0xA4CF && value != 0x303F)
            || (value >= 0xAC00 && value <= 0xD7A3)
            || (value >= 0xF900 && value <= 0xFAFF)
            || (value >= 0xFE10 && value <= 0xFE19)
            || (value >= 0xFE30 && value <= 0xFE6F)
            || (value >= 0xFF00 && value <= 0xFF60)
            || (value >= 0xFFE0 && value <= 0xFFE6)
            || (value >= 0x1F300 && value <= 0x1FAFF)
            || (value >= 0x20000 && value <= 0x3FFFD) {
            return 2
        }
        return 1
    }

    private func clearWideCell(row: Int, col: Int) {
        guard row >= 0, row < rows, col >= 0, col < cols else { return }
        if grid[row][col].isContinuation, col > 0 {
            grid[row][col - 1] = TerminalCell()
            grid[row][col] = TerminalCell()
        } else if col + 1 < cols, grid[row][col + 1].isContinuation {
            grid[row][col] = TerminalCell()
            grid[row][col + 1] = TerminalCell()
        } else {
            grid[row][col] = TerminalCell()
        }
    }

    private func appendCombining(_ ch: Character) {
        guard cursorRow >= 0, cursorRow < rows, cols > 0 else { return }
        var col = cursorCol
        if col >= cols { col = cols - 1 }
        if wrapPending { col = cols - 1 }
        if col > 0 { col -= 1 }
        while col > 0 && grid[cursorRow][col].isContinuation {
            col -= 1
        }
        let combined = String(grid[cursorRow][col].ch) + String(ch)
        if let merged = combined.first {
            grid[cursorRow][col].ch = merged
        }
    }

    private func put(_ ch: Character, widthOverride: Int? = nil, recordLast: Bool = true) {
        let character = mapped(ch)
        let rawWidth = widthOverride ?? characterWidth(character)
        if rawWidth == 0 {
            appendCombining(character)
            return
        }
        let width = min(cols, rawWidth)

        if wrapPending {
            wrapPending = false
            cursorCol = 0
            lineFeed()
        }
        guard cursorRow >= 0, cursorRow < rows, cursorCol >= 0, cursorCol < cols else { return }

        if cursorCol + width > cols {
            if autoWrap {
                cursorCol = 0
                lineFeed()
            } else {
                cursorCol = max(0, cols - width)
            }
        }
        if insertMode {
            insertChars(width)
        }
        for offset in 0..<width {
            clearWideCell(row: cursorRow, col: cursorCol + offset)
        }
        grid[cursorRow][cursorCol] = TerminalCell(ch: character, style: style)
        if width > 1 {
            for offset in 1..<width {
                grid[cursorRow][cursorCol + offset] = TerminalCell(
                    ch: " ",
                    style: style,
                    isContinuation: true
                )
            }
        }
        if recordLast {
            lastPrinted = (character, width)
        }
        cursorCol += width
        if cursorCol >= cols {
            if autoWrap { wrapPending = true }
            cursorCol = cols - 1
        }
    }

    private func lineFeed() {
        if cursorRow == scrollBottom {
            scrollUp(1)
        } else if cursorRow < rows - 1 {
            cursorRow += 1
        }
    }

    private func reverseIndex() {
        if cursorRow == scrollTop {
            scrollDown(1)
        } else if cursorRow > 0 {
            cursorRow -= 1
        }
    }

    private func moveRow(_ delta: Int) {
        cursorRow = clamp(cursorRow + delta, 0, rows - 1)
    }

    private func moveCol(_ delta: Int) {
        cursorCol = clamp(cursorCol + delta, 0, cols - 1)
    }

    private func eraseDisplay(_ mode: Int) {
        switch mode {
        case 0:
            eraseLine(0)
            if cursorRow + 1 < rows {
                for r in (cursorRow + 1)..<rows {
                    grid[r] = Array(repeating: TerminalCell(), count: cols)
                }
            }
        case 1:
            eraseLine(1)
            if cursorRow > 0 {
                for r in 0..<cursorRow {
                    grid[r] = Array(repeating: TerminalCell(), count: cols)
                }
            }
        case 2:
            grid = Self.blankGrid(cols: cols, rows: rows)
        default:
            break
        }
    }

    private func eraseLine(_ mode: Int) {
        guard cursorRow >= 0, cursorRow < rows else { return }
        switch mode {
        case 0:
            if cursorCol < cols {
                for c in cursorCol..<cols { grid[cursorRow][c] = TerminalCell() }
            }
        case 1:
            if cursorCol >= 0 {
                for c in 0...cursorCol where c < cols { grid[cursorRow][c] = TerminalCell() }
            }
        default:
            for c in 0..<cols { grid[cursorRow][c] = TerminalCell() }
        }
    }

    private func eraseChars(_ count: Int) {
        guard cursorRow >= 0, cursorRow < rows else { return }
        let end = min(cols, cursorCol + max(1, count))
        for c in cursorCol..<end { grid[cursorRow][c] = TerminalCell() }
    }

    private func insertChars(_ count: Int) {
        guard cursorRow >= 0, cursorRow < rows else { return }
        let n = max(1, count)
        for _ in 0..<n {
            grid[cursorRow].insert(TerminalCell(), at: cursorCol)
            grid[cursorRow].removeLast()
        }
    }

    private func deleteChars(_ count: Int) {
        guard cursorRow >= 0, cursorRow < rows else { return }
        let n = max(1, count)
        for _ in 0..<n where cursorCol < grid[cursorRow].count {
            grid[cursorRow].remove(at: cursorCol)
            grid[cursorRow].append(TerminalCell())
        }
    }

    private func insertLines(_ count: Int) {
        guard cursorRow >= scrollTop, cursorRow <= scrollBottom else { return }
        let n = min(max(1, count), scrollBottom - cursorRow + 1)
        let blank = Array(repeating: TerminalCell(), count: cols)
        for _ in 0..<n {
            grid.insert(blank, at: cursorRow)
            grid.remove(at: scrollBottom + 1)
        }
    }

    private func deleteLines(_ count: Int) {
        guard cursorRow >= scrollTop, cursorRow <= scrollBottom else { return }
        let n = min(max(1, count), scrollBottom - cursorRow + 1)
        let blank = Array(repeating: TerminalCell(), count: cols)
        for _ in 0..<n {
            grid.remove(at: cursorRow)
            grid.insert(blank, at: scrollBottom)
        }
    }

    private func scrollUp(_ count: Int) {
        guard scrollTop < scrollBottom else { return }
        let n = min(max(1, count), scrollBottom - scrollTop + 1)
        let blank = Array(repeating: TerminalCell(), count: cols)
        for _ in 0..<n {
            grid.remove(at: scrollTop)
            grid.insert(blank, at: scrollBottom)
        }
    }

    private func scrollDown(_ count: Int) {
        guard scrollTop < scrollBottom else { return }
        let n = min(max(1, count), scrollBottom - scrollTop + 1)
        let blank = Array(repeating: TerminalCell(), count: cols)
        for _ in 0..<n {
            grid.remove(at: scrollBottom)
            grid.insert(blank, at: scrollTop)
        }
    }

    private func saveCursor() {
        savedCursorRow = cursorRow
        savedCursorCol = cursorCol
    }

    private func restoreCursor() {
        cursorRow = clamp(savedCursorRow, 0, rows - 1)
        cursorCol = clamp(savedCursorCol, 0, cols - 1)
        wrapPending = false
    }

    // MARK: - SGR

    private func applySGR(_ values: [Int]) {
        let params = values.isEmpty ? [0] : values
        var i = 0
        while i < params.count {
            let code = params[i]
            switch code {
            case 0:
                style = TerminalStyle()
            case 1:
                style.bold = true
            case 2:
                style.dim = true
            case 3:
                style.italic = true
            case 4:
                style.underline = true
            case 7:
                style.reverse = true
            case 22:
                style.bold = false
                style.dim = false
            case 23:
                style.italic = false
            case 24:
                style.underline = false
            case 27:
                style.reverse = false
            case 30...37:
                style.fg = Self.ansiColor(code - 30)
            case 39:
                style.fg = nil
            case 40...47:
                style.bg = Self.ansiColor(code - 40)
            case 49:
                style.bg = nil
            case 90...97:
                style.fg = Self.ansiColor(code - 90 + 8)
            case 100...107:
                style.bg = Self.ansiColor(code - 100 + 8)
            case 38, 48:
                guard i + 1 < params.count else {
                    i = params.count
                    continue
                }
                let mode = params[i + 1]
                if mode == 5, i + 2 < params.count {
                    let color = Self.color256(params[i + 2])
                    if code == 38 { style.fg = color } else { style.bg = color }
                    i += 2
                } else if mode == 2, i + 4 < params.count {
                    let r = CGFloat(clamp(params[i + 2], 0, 255)) / 255
                    let g = CGFloat(clamp(params[i + 3], 0, 255)) / 255
                    let b = CGFloat(clamp(params[i + 4], 0, 255)) / 255
                    let color = NSColor(calibratedRed: r, green: g, blue: b, alpha: 1)
                    if code == 38 { style.fg = color } else { style.bg = color }
                    i += 4
                } else {
                    i += 1
                }
            default:
                break
            }
            i += 1
        }
    }

    private static func ansiColor(_ index: Int) -> NSColor {
        switch index {
        case 0: return .labelColor
        case 1: return .systemRed
        case 2: return .systemGreen
        case 3: return .systemYellow
        case 4: return .systemBlue
        case 5: return .systemPurple
        case 6: return .systemTeal
        case 7: return .secondaryLabelColor
        case 8: return .tertiaryLabelColor
        case 9: return .systemRed
        case 10: return .systemGreen
        case 11: return .systemYellow
        case 12: return .systemBlue
        case 13: return .systemPurple
        case 14: return .systemTeal
        default: return .labelColor
        }
    }

    private static func color256(_ index: Int) -> NSColor {
        if index < 16 { return ansiColor(index) }
        if index >= 232 {
            let level = CGFloat(8 + (index - 232) * 10) / 255
            return NSColor(calibratedRed: level, green: level, blue: level, alpha: 1)
        }
        let cubeIndex = max(0, min(215, index - 16))
        let levels: [CGFloat] = [0, 95, 135, 175, 215, 255]
        let r = levels[cubeIndex / 36] / 255
        let g = levels[(cubeIndex / 6) % 6] / 255
        let b = levels[cubeIndex % 6] / 255
        return NSColor(calibratedRed: r, green: g, blue: b, alpha: 1)
    }

    // MARK: - Render

    func render() -> NSAttributedString {
        let result = NSMutableAttributedString()
        for r in 0..<rows {
            var runText = ""
            var runStyle: TerminalStyle?
            func flush() {
                guard !runText.isEmpty, let runStyle else { return }
                result.append(NSAttributedString(
                    string: runText,
                    attributes: attributes(for: runStyle)
                ))
                runText = ""
            }
            for c in 0..<cols {
                var cell = grid[r][c]
                if cursorVisible && r == cursorRow && c == cursorCol {
                    cell.style.reverse.toggle()
                }
                if runStyle == nil || runStyle! != cell.style {
                    flush()
                    runStyle = cell.style
                }
                if !cell.isContinuation {
                    runText.append(cell.ch)
                }
            }
            flush()
            if r < rows - 1 {
                result.append(NSAttributedString(
                    string: "\n",
                    attributes: attributes(for: TerminalStyle())
                ))
            }
        }
        return result
    }

    private func attributes(for style: TerminalStyle) -> [NSAttributedString.Key: Any] {
        let size: CGFloat = 13
        let weight: NSFont.Weight = style.bold ? .bold : .regular
        var font = NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        if style.italic {
            let descriptor = font.fontDescriptor.withSymbolicTraits(.italic)
            font = NSFont(descriptor: descriptor, size: size) ?? font
        }

        var fg = style.fg ?? defaultFG
        var bg = style.bg
        if style.reverse {
            let newBg = fg
            let newFg = bg ?? defaultBG
            fg = newFg
            bg = newBg
        }
        if style.dim {
            fg = style.fg == nil ? .secondaryLabelColor : fg.withAlphaComponent(0.65)
        }

        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: fg
        ]
        if let bg {
            attrs[.backgroundColor] = bg
        }
        if style.underline {
            attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        return attrs
    }

    private func clamp(_ value: Int, _ lower: Int, _ upper: Int) -> Int {
        min(max(value, lower), upper)
    }

    private func respond(_ string: String) {
        responseHandler?(Data(string.utf8))
    }
}
