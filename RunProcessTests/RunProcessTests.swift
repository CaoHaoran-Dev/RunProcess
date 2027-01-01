//
//  RunProcessTests.swift
//  RunProcessTests
//
//  Created by Haoran on 2026/9/13.
//

import XCTest
import AppKit
import SwiftUI

#if BETA
@testable import RunProcess_Preview
#else
@testable import RunProcess
#endif

// MARK: - CommandPreprocessor

final class CommandPreprocessorTests: XCTestCase {

    func testAppBundleGetsOpenPrefix() {
        XCTAssertEqual(
            CommandPreprocessor.process("/Applications/Safari.app"),
            "open /Applications/Safari.app")
    }

    func testAppBundleWithSpaceGetsQuoted() {
        XCTAssertEqual(
            CommandPreprocessor.process("/Applications/My App.app"),
            "open \"/Applications/My App.app\"")
    }

    func testAppBundleTrailingSlashGetsOpenPrefix() {
        XCTAssertEqual(
            CommandPreprocessor.process("/Applications/Safari.app/"),
            "open /Applications/Safari.app/")
    }

    func testQuotedAppBundleUnwrapsThenQuotes() {
        XCTAssertEqual(
            CommandPreprocessor.process("\"/Applications/My App.app\""),
            "open \"/Applications/My App.app\"")
    }

    func testAppContentsPathExtractsAppBundle() {
        XCTAssertEqual(
            CommandPreprocessor.process("/Applications/Safari.app/Contents/MacOS/Safari"),
            "open /Applications/Safari.app")
    }

    func testAppContentsPathWithSpaceGetsQuoted() {
        XCTAssertEqual(
            CommandPreprocessor.process("/Applications/My App.app/Contents/MacOS/MyApp"),
            "open \"/Applications/My App.app\"")
    }

    func testOpenPrefixIsPreserved() {
        XCTAssertEqual(CommandPreprocessor.process("open ."), "open .")
    }

    func testStartPrefixIsPreserved() {
        XCTAssertEqual(CommandPreprocessor.process("start ."), "start .")
    }

    func testPlainCommandUnchanged() {
        XCTAssertEqual(CommandPreprocessor.process("ls -la"), "ls -la")
    }

    func testTrimsWhitespace() {
        XCTAssertEqual(CommandPreprocessor.process("  ls -la  "), "ls -la")
    }

    func testInteractiveDetected() {
        XCTAssertTrue(CommandPreprocessor.isInteractive("vim"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("top"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("python3 script.py"))
    }

    func testPipedInteractiveIsNotInteractive() {
        XCTAssertFalse(CommandPreprocessor.isInteractive("echo hi | vim"))
    }

    func testRedirectOnInteractiveIsNotInteractive() {
        XCTAssertFalse(CommandPreprocessor.isInteractive("top > out.txt"))
    }

    func testInteractiveWithRedirectInQuotesStillInteractive() {
        XCTAssertTrue(CommandPreprocessor.isInteractive("top \"a > b\""))
    }

    func testNonInteractiveCommand() {
        XCTAssertFalse(CommandPreprocessor.isInteractive("ls -la"))
        XCTAssertFalse(CommandPreprocessor.isInteractive("git status"))
    }

    func testAbsolutePathInteractiveCommandIsDetected() {
        XCTAssertTrue(CommandPreprocessor.isInteractive("/usr/bin/nano notes.txt"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("/opt/homebrew/bin/htop"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("\"/Users/me/My Tools/htop\""))
        XCTAssertFalse(CommandPreprocessor.isInteractive("/bin/echo hi"))
        XCTAssertFalse(CommandPreprocessor.isInteractive("/opt/homebrew/bin/htop | cat"))
    }

    func testExpandedInteractiveDetectionRange() {
        XCTAssertTrue(CommandPreprocessor.isInteractive("python3.12 script.py"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("/usr/local/bin/node server.js"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("env FOO=1 vim file.txt"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("nice -n 10 htop"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("command htop"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("git commit"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("git add -p"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("git rebase -i HEAD~2"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("rm -i file"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("crontab -e"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("sudo apt install foo"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("kubectl edit deploy demo"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("docker exec -it web sh"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("gh auth login"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("btop"))
        XCTAssertTrue(CommandPreprocessor.isInteractive("yazi"))

        XCTAssertFalse(CommandPreprocessor.isInteractive("git commit -m 'msg'"))
        XCTAssertFalse(CommandPreprocessor.isInteractive("git add ."))
        XCTAssertFalse(CommandPreprocessor.isInteractive("grep -i foo file"))
        XCTAssertFalse(CommandPreprocessor.isInteractive("env FOO=1 echo hi"))
        XCTAssertFalse(CommandPreprocessor.isInteractive("nice -n 10 echo hi"))
    }

    func testAbsolutePathCLIInAppBundleIsNotOpenedAsApp() {
        let cli = "/Applications/Code.app/Contents/Resources/app/bin/code --version"
        XCTAssertEqual(CommandPreprocessor.process(cli), cli)
        let helper = "/Applications/Demo.app/Contents/MacOS/helper --flag"
        XCTAssertEqual(CommandPreprocessor.process(helper), helper)
        XCTAssertEqual(CommandPreprocessor.process("/usr/local/bin/mytool --flag"),
                       "/usr/local/bin/mytool --flag")
    }
}

// MARK: - ShellQuoting

final class ShellQuotingTests: XCTestCase {

    func testPlainPathUnchanged() {
        XCTAssertEqual(ShellQuoting.quote("/usr/bin/ls"), "/usr/bin/ls")
    }

    func testPathWithSpaceQuoted() {
        XCTAssertEqual(ShellQuoting.quote("/Applications/My App.app"),
                       "\"/Applications/My App.app\"")
    }

    func testPathWithDoubleQuoteEscaped() {
        XCTAssertEqual(ShellQuoting.quote("/tmp/a\"b"), "\"/tmp/a\\\"b\"")
    }

    func testPathWithBackslashEscaped() {
        XCTAssertEqual(ShellQuoting.quote("/tmp/a\\b"), "\"/tmp/a\\\\b\"")
    }

    func testTildeAndAllowedCharsUnchanged() {
        XCTAssertEqual(ShellQuoting.quote("~/bin/tool-1.0_2@x+y"),
                       "~/bin/tool-1.0_2@x+y")
    }

    func testQuoteAllJoinsWithSpace() {
        XCTAssertEqual(ShellQuoting.quoteAll(["/a", "/b c"]),
                       "/a \"/b c\"")
    }
}

// MARK: - AppSettings

final class AppSettingsTests: XCTestCase {

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: AppSettings.Keys.defaultWorkingDirectory)
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: AppSettings.Keys.defaultWorkingDirectory)
        super.tearDown()
    }

    func testEmptyWorkingDirectoryResolvesToHome() {
        AppSettings.defaultWorkingDirectoryRaw = ""
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        XCTAssertEqual(AppSettings.resolvedWorkingDirectory, home)
        XCTAssertTrue(AppSettings.isWorkingDirectoryValid)
        XCTAssertEqual(AppSettings.displayWorkingDirectory, "")
    }

    func testInvalidWorkingDirectoryFallsBackToHome() {
        AppSettings.defaultWorkingDirectoryRaw = "/nonexistent/path/xyz"
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        XCTAssertEqual(AppSettings.resolvedWorkingDirectory, home)
        XCTAssertFalse(AppSettings.isWorkingDirectoryValid)
    }

    func testValidWorkingDirectoryIsUsed() {
        AppSettings.defaultWorkingDirectoryRaw = "/tmp"
        XCTAssertEqual(AppSettings.resolvedWorkingDirectory, "/tmp")
        XCTAssertTrue(AppSettings.isWorkingDirectoryValid)
    }

    func testDisplayWorkingDirectoryAbbreviatesHome() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        AppSettings.defaultWorkingDirectoryRaw = home + "/Projects"
        XCTAssertEqual(AppSettings.displayWorkingDirectory, "~/Projects")
    }

    func testPTYSettingsRoundTrip() {
        let oldSession = AppSettings.sessionModeEnabled
        let oldPTY = AppSettings.ptyEnabled
        defer {
            AppSettings.sessionModeEnabled = oldSession
            AppSettings.ptyEnabled = oldPTY
        }
        AppSettings.sessionModeEnabled = false
        AppSettings.ptyEnabled = true
        XCTAssertTrue(AppSettings.ptyEnabled)

        AppSettings.sessionModeEnabled = true
        XCTAssertTrue(AppSettings.ptyEnabled)
        AppSettings.sessionModeEnabled = false
        XCTAssertTrue(AppSettings.ptyEnabled, "PTY should not depend on Session Mode")

        AppSettings.ptyEnabled = false
        XCTAssertFalse(AppSettings.ptyEnabled)
    }
}

// MARK: - PTY

final class PTYCommandRunnerTests: XCTestCase {

    func testPTYCommandSeesTTYAndCapturesOutput() {
        let expectation = expectation(description: "PTY command finished")
        var captured: Result<String, Error>?
        _ = PTYCommandRunner.shared.execute(
            "if [ -t 1 ]; then echo TTY_OK; else echo NOT_TTY; fi; printf 'hello\\n'",
            shellPath: "/bin/zsh",
            workingDirectory: NSTemporaryDirectory(),
            extraPath: "",
            timeout: 5,
            completion: { result in
                captured = result
                expectation.fulfill()
            }
        )
        wait(for: [expectation], timeout: 10)

        guard let captured else {
            XCTFail("PTY execution did not complete")
            return
        }
        switch captured {
        case .success(let output):
            XCTAssertTrue(output.contains("TTY_OK"))
            XCTAssertTrue(output.contains("hello"))
            XCTAssertFalse(output.contains("\r"))
        case .failure(let error):
            if (error as NSError).code == Int(EPERM) {
                XCTAssertTrue(true, "PTY is unavailable in this environment")
            } else {
                XCTFail("PTY execution failed: \(error)")
            }
        }
    }
}

// MARK: - Terminal Emulator

final class TerminalEmulatorTests: XCTestCase {

    func testPlainTextAndCursorPositioning() {
        let terminal = TerminalEmulator(cols: 20, rows: 4)
        terminal.feed(Data("hello\r\nworld".utf8))
        let rendered = terminal.render().string
        XCTAssertTrue(rendered.contains("hello"))
        XCTAssertTrue(rendered.contains("world"))

        terminal.feed(Data("\u{1B}[2;1HX".utf8))
        let updated = terminal.render().string
        XCTAssertTrue(updated.contains("Xorld"))
    }

    func testAlternateScreenRestoresMainScreen() {
        let terminal = TerminalEmulator(cols: 20, rows: 4)
        terminal.feed(Data("main".utf8))
        terminal.feed(Data("\u{1B}[?1049h\u{1B}[HALT".utf8))
        XCTAssertTrue(terminal.render().string.contains("ALT"))

        terminal.feed(Data("\u{1B}[?1049l".utf8))
        let restored = terminal.render().string
        XCTAssertTrue(restored.contains("main"))
        XCTAssertFalse(restored.contains("ALT"))
    }

    func testTerminalModesAndResponses() {
        let terminal = TerminalEmulator(cols: 20, rows: 4)
        var responses: [String] = []
        terminal.responseHandler = { responses.append(String(decoding: $0, as: UTF8.self)) }

        terminal.feed(Data("hi\u{1B}[6n".utf8))
        XCTAssertEqual(responses.last, "\u{1B}[1;3R")

        terminal.feed(Data("\u{1B}[?1h\u{1B}[?2004h".utf8))
        XCTAssertTrue(terminal.applicationCursorKeys)
        XCTAssertTrue(terminal.bracketedPasteEnabled)
        terminal.feed(Data("\u{1B}[?1l\u{1B}[?2004l".utf8))
        XCTAssertFalse(terminal.applicationCursorKeys)
        XCTAssertFalse(terminal.bracketedPasteEnabled)
    }

    func testWideCharactersAndDECSpecialGraphics() {
        let wide = TerminalEmulator(cols: 10, rows: 2)
        wide.feed(Data("你好X".utf8))
        let wideText = wide.render().string
        XCTAssertTrue(wideText.contains("你"))
        XCTAssertTrue(wideText.contains("好"))
        XCTAssertTrue(wideText.contains("X"))

        let graphics = TerminalEmulator(cols: 10, rows: 2)
        graphics.feed(Data("\u{1B}(0qxj\u{1B}(B".utf8))
        let graphicsText = graphics.render().string
        XCTAssertTrue(graphicsText.contains("─"))
        XCTAssertTrue(graphicsText.contains("│"))
        XCTAssertTrue(graphicsText.contains("┘"))
    }

    func testUTF8SplitAcrossChunks() {
        let terminal = TerminalEmulator(cols: 10, rows: 2)
        terminal.feed(Data([0xE4, 0xBD]))
        terminal.feed(Data([0xA0]))
        XCTAssertTrue(terminal.render().string.contains("你"))
        terminal.feed(Data("好".utf8))
        XCTAssertTrue(terminal.render().string.contains("好"))
    }

    func testInsertModeAndTabStops() {
        let terminal = TerminalEmulator(cols: 16, rows: 2)
        terminal.feed(Data("abc\r\u{1B}[4h\u{1B}[1;1HX\u{1B}[4l".utf8))
        XCTAssertTrue(terminal.render().string.contains("Xabc"))

        terminal.feed(Data("\r\n\tZ".utf8))
        let lines = terminal.render().string.components(separatedBy: "\n")
        XCTAssertTrue(lines[1].hasPrefix("        Z"))
    }
}

// MARK: - Terminal Interaction Detector

final class TerminalInteractionDetectorTests: XCTestCase {

    func testPlainColoredOutputIsNotInteractive() {
        let detector = TerminalInteractionDetector()
        let data = Data("hello\r\n\u{1B}[31mred\u{1B}[0m\r\n".utf8)
        XCTAssertFalse(detector.feed(data))
        XCTAssertFalse(detector.isInteractive)
    }

    func testControlSequenceAcrossChunksIsDetected() {
        let detector = TerminalInteractionDetector()
        XCTAssertFalse(detector.feed(Data("\u{1B}[?104".utf8)))
        XCTAssertTrue(detector.feed(Data("9h\u{1B}[H".utf8)))
        XCTAssertTrue(detector.isInteractive)
        let buffered = String(decoding: detector.takeBufferedData(), as: UTF8.self)
        XCTAssertEqual(buffered, "\u{1B}[?1049h\u{1B}[H")
    }

    func testCursorAndQuerySequencesAreDetected() {
        let cursor = TerminalInteractionDetector()
        XCTAssertTrue(cursor.feed(Data("\u{1B}[2J".utf8)))

        let query = TerminalInteractionDetector()
        XCTAssertTrue(query.feed(Data("\u{1B}[6n".utf8)))
    }
}

// MARK: - CommandHistory

final class CommandHistoryTests: XCTestCase {

    private let history = CommandHistory.shared

    override func setUp() {
        super.setUp()
        history.clearAll()
    }

    override func tearDown() {
        history.clearAll()
        super.tearDown()
    }

    func testRecordAndQuery() {
        history.record("git status")
        history.record("git status")
        history.record("git pull")

        let results = history.query(prefix: "git")
        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results.first?.command, "git status")
        XCTAssertEqual(results.first?.count, 2)
    }

    func testRecordIncrementsCount() {
        history.record("ls")
        history.record("ls")
        history.record("ls")
        let all = history.getAll()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.command, "ls")
        XCTAssertEqual(all.first?.count, 3)
    }

    func testEmptyCommandIgnored() {
        history.record("   ")
        history.record("")
        XCTAssertEqual(history.count(), 0)
    }

    func testTrimmedCommandRecorded() {
        history.record("  git status  ")
        let all = history.getAll()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.command, "git status")
    }

    func testQueryByPrefixFilters() {
        history.record("git status")
        history.record("grep foo")
        history.record("ls")
        let results = history.query(prefix: "g")
        XCTAssertEqual(Set(results.map { $0.command }), ["git status", "grep foo"])
    }

    func testQueryEmptyPrefixReturnsEmpty() {
        history.record("ls")
        XCTAssertTrue(history.query(prefix: "").isEmpty)
        XCTAssertTrue(history.queryByFrecency(prefix: "").isEmpty)
    }

    func testSearchFuzzyMatches() {
        history.record("git status")
        history.record("git pull --rebase")
        history.record("ls -lah")

        let results = history.search("gst")
        XCTAssertTrue(results.contains { $0.command == "git status" })
        XCTAssertFalse(results.contains { $0.command == "ls -lah" })
    }

    func testSearchEmptyQueryReturnsRecent() {
        history.record("ls")
        history.record("pwd")
        let results = history.search("")
        XCTAssertFalse(results.isEmpty)
    }

    func testClearAll() {
        history.record("ls")
        XCTAssertEqual(history.count(), 1)
        history.clearAll()
        XCTAssertEqual(history.count(), 0)
    }
}

// MARK: - Suggestion

final class SuggestionTests: XCTestCase {

    func testEqualityIgnoresCountAndSubtitle() {
        let a = Suggestion(text: "ls", type: .history, historyCount: 1)
        let b = Suggestion(text: "ls", type: .history, historyCount: 5)
        XCTAssertEqual(a, b)

        let c = Suggestion(text: "gs", type: .alias, subtitle: "gs")
        let d = Suggestion(text: "gs", type: .alias, subtitle: "other")
        XCTAssertEqual(c, d)
    }

    func testEqualityConsidersTextAndType() {
        let a = Suggestion(text: "git", type: .history, historyCount: 1)
        let b = Suggestion(text: "git", type: .command)
        XCTAssertNotEqual(a, b)

        let c = Suggestion(text: "git", type: .command)
        let d = Suggestion(text: "gitx", type: .command)
        XCTAssertNotEqual(c, d)
    }

    func testHistoryBeatsCommand() {
        let h = Suggestion(text: "git", type: .history, historyCount: 3)
        let c = Suggestion(text: "git", type: .command)
        XCTAssertGreaterThan(h.priority, c.priority)
    }

    func testAliasHasHighestPriority() {
        let alias = Suggestion(text: "git status", type: .alias)
        let history = Suggestion(text: "git status", type: .history, historyCount: 100)
        let command = Suggestion(text: "git status", type: .command)
        let path = Suggestion(text: "/tmp/x", type: .path)

        XCTAssertGreaterThan(alias.priority, history.priority)
        XCTAssertGreaterThan(history.priority, command.priority)
        XCTAssertGreaterThan(command.priority, path.priority)
    }
    
    func testWorkflowHasHighestPriority() {
        let workflow = Suggestion(text: "deploy", type: .workflow)
        let alias = Suggestion(text: "deploy", type: .alias)
        
        XCTAssertGreaterThan(workflow.priority, alias.priority)
    }

    func testHistoryCountClampedInPriority() {
        let low = Suggestion(text: "x", type: .history, historyCount: -5)
        let high = Suggestion(text: "x", type: .history, historyCount: 999)
        XCTAssertEqual(low.historyCount, 0)
        XCTAssertEqual(high.historyCount, 100)
        XCTAssertLessThan(low.priority, high.priority)
    }

    func testIconNames() {
        XCTAssertEqual(Suggestion.SuggestionType.alias.iconName, "wand.and.stars")
        XCTAssertEqual(Suggestion.SuggestionType.history.iconName, "clock.arrow.circlepath")
        XCTAssertEqual(Suggestion.SuggestionType.command.iconName, "terminal")
        XCTAssertEqual(Suggestion.SuggestionType.path.iconName, "folder")
        
        XCTAssertEqual(Suggestion.SuggestionType.workflow.iconName, "doc.text.fill")
    }
}

// MARK: - ErrorClassifier

final class ErrorClassifierTests: XCTestCase {

    func testCommandNotFound() {
        let kind = ErrorClassifier.classify("zsh: command not found: foo")
        if case .commandNotFound(let name)? = kind {
            XCTAssertEqual(name, "foo")
        } else {
            XCTFail("Expected commandNotFound, got \(String(describing: kind))")
        }
    }

    func testPermissionDenied() {
        let kind = ErrorClassifier.classify("Permission denied")
        if case .permissionDenied? = kind {
        } else {
            XCTFail("Expected permissionDenied, got \(String(describing: kind))")
        }
    }

    func testFileNotFound() {
        let kind = ErrorClassifier.classify("No such file or directory")
        if case .fileNotFound? = kind {
        } else {
            XCTFail("Expected fileNotFound, got \(String(describing: kind))")
        }
    }

    func testNetwork() {
        let kind = ErrorClassifier.classify("Could not resolve host: example.com")
        if case .network? = kind {
        } else {
            XCTFail("Expected network, got \(String(describing: kind))")
        }
    }

    func testSyntax() {
        let kind = ErrorClassifier.classify("zsh: parse error near `}'")
        if case .syntax? = kind {
        } else {
            XCTFail("Expected syntax, got \(String(describing: kind))")
        }
    }

    func testNone() {
        XCTAssertNil(ErrorClassifier.classify("everything is fine"))
    }

    func testTTYError() {
        XCTAssertTrue(ErrorClassifier.isTTYError("stdin is not a tty"))
        XCTAssertTrue(ErrorClassifier.isTTYError("a terminal is required"))
        XCTAssertFalse(ErrorClassifier.isTTYError("command not found"))
    }

    func testANSIStrippedBeforeClassify() {
        let colored = "\u{1B}[31mzsh: command not found: foo\u{1B}[0m"
        let kind = ErrorClassifier.classify(colored)
        if case .commandNotFound(let name)? = kind {
            XCTAssertEqual(name, "foo")
        } else {
            XCTFail("Expected commandNotFound, got \(String(describing: kind))")
        }
    }
}

// MARK: - ANSIParser

final class ANSIParserTests: XCTestCase {

    func testStripANSIRemovesColorCodes() {
        let input = "\u{1B}[31mred\u{1B}[0m plain"
        XCTAssertEqual(ANSIParser.stripANSI(input), "red plain")
    }

    func testStripANSILeavesPlainText() {
        XCTAssertEqual(ANSIParser.stripANSI("hello world"), "hello world")
    }

    func testParseWithoutColorsReturnsStrippedText() {
        let input = "\u{1B}[32mgreen\u{1B}[0m"
        let attr = ANSIParser.parse(input)
        XCTAssertEqual(attr.string, "green")
    }
}

// MARK: - AliasStore

final class AliasExpansionTests: XCTestCase {

    private let store = AliasStore.shared
    private let testName = "__rp_test_alias__"

    override func setUp() {
        super.setUp()
        store.remove(name: testName)
    }

    override func tearDown() {
        store.remove(name: testName)
        super.tearDown()
    }

    func testExpandAliasReplacesFirstToken() {
        store.add(CommandAlias(name: testName, expansion: "echo hello"))
        XCTAssertEqual(store.expandAlias(in: testName), "echo hello")
    }

    func testExpandAliasKeepsArguments() {
        store.add(CommandAlias(name: testName, expansion: "echo hello"))
        XCTAssertEqual(store.expandAlias(in: "\(testName) world"), "echo hello world")
    }

    func testExpandAliasUnknownTokenUnchanged() {
        let input = "definitely-not-an-alias"
        XCTAssertEqual(store.expandAlias(in: input), input)
    }

    func testExpandAliasEmptyStringUnchanged() {
        XCTAssertEqual(store.expandAlias(in: ""), "")
    }

    func testExpandAliasWithInfoReturnsKeepFlag() {
        store.add(CommandAlias(
            name: testName,
            expansion: "echo hello",
            keepAliasOnExecute: true))
        let result = store.expandAliasWithInfo(in: "\(testName) world")
        XCTAssertEqual(result.command, "echo hello world")
        XCTAssertEqual(result.alias?.name, testName)
        XCTAssertEqual(result.alias?.keepAliasOnExecute, true)
    }

    func testLegacyAliasDefaultsToExpandOnExecute() throws {
        let legacy = Data(#"{"name":"x","expansion":"echo hi"}"#.utf8)
        let alias = try JSONDecoder().decode(CommandAlias.self, from: legacy)
        XCTAssertFalse(alias.keepAliasOnExecute)

        let encoded = String(decoding: try JSONEncoder().encode(alias), as: UTF8.self)
        XCTAssertFalse(encoded.contains("keepAliasOnExecute"))

        let kept = CommandAlias(name: "x", expansion: "echo hi", keepAliasOnExecute: true)
        let encodedKept = String(decoding: try JSONEncoder().encode(kept), as: UTF8.self)
        XCTAssertTrue(encodedKept.contains("keepAliasOnExecute"))
    }
}

// MARK: - SessionFrame（弱断言，只校验返回尺寸合理、不崩溃）

final class SessionFrameTests: XCTestCase {

    func testCalculateSafeFrameKeepsWindowSize() {
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = Session.calculateSafeFrame(screenRect: screen,
                                               windowWidth: 600,
                                               windowHeight: 140)
        XCTAssertEqual(frame.width, 600, accuracy: 0.5)
        XCTAssertEqual(frame.height, 140, accuracy: 0.5)
        XCTAssertTrue(frame.origin.x.isFinite)
        XCTAssertTrue(frame.origin.y.isFinite)
    }

    func testCalculateSafeFrameCentersOnWideScreen() {
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = Session.calculateSafeFrame(screenRect: screen,
                                               windowWidth: 600,
                                               windowHeight: 140)
        XCTAssertEqual(frame.midX, screen.midX, accuracy: 1.0)
    }

    func testCalculateSafeFrameDoesNotCrashOnNarrowScreen() {
        let screen = NSRect(x: 0, y: 0, width: 400, height: 900)
        let frame = Session.calculateSafeFrame(screenRect: screen,
                                               windowWidth: 600,
                                               windowHeight: 140)
        XCTAssertTrue(frame.origin.x.isFinite)
        XCTAssertTrue(frame.origin.y.isFinite)
        XCTAssertEqual(frame.width, 600, accuracy: 0.5)
        XCTAssertEqual(frame.height, 140, accuracy: 0.5)
    }

    func testCalculateSafeFrameStaysInsideVerticalBounds() {
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = Session.calculateSafeFrame(screenRect: screen,
                                               windowWidth: 600,
                                               windowHeight: 140)
        XCTAssertGreaterThanOrEqual(frame.minY, screen.minY + 20 - 0.5)
        XCTAssertLessThanOrEqual(frame.maxY, screen.maxY - 40 + 0.5)
    }
}

// MARK: - HostAddress

final class HostAddressTests: XCTestCase {

    func testStripPortFromIPv4() {
        XCTAssertEqual(HostAddress.stripPort("192.168.1.10:52731"), "192.168.1.10")
    }

    func testStripPortFromBracketedIPv6() {
        XCTAssertEqual(HostAddress.stripPort("[fe80::1]:52731"), "fe80::1")
    }

    func testStripPortLeavesBareIPv6() {
        XCTAssertEqual(HostAddress.stripPort("fe80::1"), "fe80::1")
        XCTAssertEqual(HostAddress.stripPort("::1"), "::1")
    }

    func testStripPortLeavesHostname() {
        XCTAssertEqual(HostAddress.stripPort("mac.local"), "mac.local")
        XCTAssertEqual(HostAddress.stripPort("mac.local:52731"), "mac.local")
    }

    func testIsIPv4() {
        XCTAssertTrue(HostAddress.isIPv4("127.0.0.1"))
        XCTAssertTrue(HostAddress.isIPv4("192.168.1.10"))
        XCTAssertFalse(HostAddress.isIPv4("256.1.1.1"))
        XCTAssertFalse(HostAddress.isIPv4("fe80::1"))
    }

    func testIsIPv6() {
        XCTAssertTrue(HostAddress.isIPv6("::1"))
        XCTAssertTrue(HostAddress.isIPv6("fe80::1"))
        XCTAssertFalse(HostAddress.isIPv6("127.0.0.1"))
        XCTAssertFalse(HostAddress.isIPv6("[::1]"))
    }

    func testIsHostname() {
        XCTAssertTrue(HostAddress.isHostname("mac.local"))
        XCTAssertTrue(HostAddress.isHostname("example.com"))
        XCTAssertFalse(HostAddress.isHostname(""))
        XCTAssertFalse(HostAddress.isHostname("-bad.local"))
    }

    func testIsValidAcceptsIPv4IPv6Hostname() {
        XCTAssertTrue(HostAddress.isValid("127.0.0.1"))
        XCTAssertTrue(HostAddress.isValid("::1"))
        XCTAssertTrue(HostAddress.isValid("mac.local"))
        XCTAssertFalse(HostAddress.isValid("bad host"))
    }

    func testFormattedForURLWrapsIPv6() {
        XCTAssertEqual(HostAddress.formattedForURL("::1"), "[::1]")
        XCTAssertEqual(HostAddress.formattedForURL("127.0.0.1"), "127.0.0.1")
        XCTAssertEqual(HostAddress.formattedForURL("mac.local"), "mac.local")
    }

    func testBareHostRemovesBrackets() {
        XCTAssertEqual(HostAddress.bareHost("[::1]"), "::1")
        XCTAssertEqual(HostAddress.bareHost("[fe80::1]:52731"), "fe80::1")
    }
}

// MARK: - RemoteHost

final class RemoteHostTests: XCTestCase {

    func testIdUsesHashSeparator() {
        let host = RemoteHost(name: "Mac", host: "192.168.1.10", port: 52731)
        XCTAssertEqual(host.id, "192.168.1.10#52731")
    }

    func testIdForIPv6HasNoBrackets() {
        let host = RemoteHost(name: "Mac", host: "[fe80::1]:52731", port: 52731)
        XCTAssertEqual(host.host, "fe80::1")
        XCTAssertEqual(host.id, "fe80::1#52731")
    }

    func testInitStripsPortFromHost() {
        let host = RemoteHost(name: "Mac", host: "192.168.1.10:9999", port: 52731)
        XCTAssertEqual(host.host, "192.168.1.10")
        XCTAssertEqual(host.port, 52731)
    }
}

// MARK: - RemoteExecPayload

final class RemoteExecPayloadTests: XCTestCase {

    func testExecKindRoundTrip() throws {
        for kind in [RemoteExecPayload.Kind.command,
                     .sudo, .workflow, .alias, .history, .file] {
            let payload = RemoteExecPayload(
                id: "1",
                cmd: "echo hi",
                kind: kind.rawValue,
                timeout: 10
            )
            let data = try JSONEncoder().encode(payload)
            let decoded = try JSONDecoder().decode(RemoteExecPayload.self, from: data)
            XCTAssertEqual(decoded.execKind, kind)
            XCTAssertEqual(decoded.id, "1")
            XCTAssertEqual(decoded.cmd, "echo hi")
        }
    }

    func testUnknownKindFallsBackToCommand() throws {
        let payload = RemoteExecPayload(id: "1", cmd: "ls", kind: "nope", timeout: 10)
        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(RemoteExecPayload.self, from: data)
        XCTAssertEqual(decoded.execKind, .command)
    }
}

// MARK: - RemoteAccessPolicy（token 匹配）

final class RemoteAccessPolicyTests: XCTestCase {

    private let store = RemoteAccessPolicyStore.shared
    private let testWords = [
        "__rp_rm__",
        "__rp_RM__",
        "__rp_shutdown__"
    ]

    override func setUp() {
        super.setUp()
        for word in testWords {
            store.removeBlockedWord(word)
        }
    }

    override func tearDown() {
        for word in testWords {
            store.removeBlockedWord(word)
        }
        super.tearDown()
    }

    func testExactTokenMatch() {
        store.addBlockedWord("__rp_rm__")
        XCTAssertEqual(store.matchedBlockedWord(in: "__rp_rm__ -rf /"), "__rp_rm__")
    }

    func testTokenInsideCommandSubstitution() {
        store.addBlockedWord("__rp_rm__")
        XCTAssertEqual(store.matchedBlockedWord(in: "echo $(__rp_rm__ -rf /)"), "__rp_rm__")
    }

    func testPathSuffixMatches() {
        store.addBlockedWord("__rp_rm__")
        XCTAssertEqual(store.matchedBlockedWord(in: "/bin/__rp_rm__ -rf /"), "__rp_rm__")
    }

    func testSubstringIsNotMatched() {
        store.addBlockedWord("__rp_rm__")
        XCTAssertNil(store.matchedBlockedWord(in: "__rp_rm__extra foo"))
    }

    func testCaseInsensitive() {
        store.addBlockedWord("__rp_RM__")
        XCTAssertEqual(store.matchedBlockedWord(in: "__rp_rm__ -rf /"), "__rp_RM__")
    }

    func testNoWordsReturnsNil() {
        XCTAssertNil(store.matchedBlockedWord(in: "__rp_rm__ -rf /"))
    }

    /// 回归测试：一项能力都不允许时，所有请求都必须被拒绝（fail closed）。
    func testNoCapabilitiesMeansEverythingRejected() {
        let previouslyAllowed = RemoteCapability.allCases.filter { store.isAllowed($0) }
        for capability in RemoteCapability.allCases {
            store.setAllowed(capability, enabled: false)
        }
        defer {
            for capability in RemoteCapability.allCases {
                store.setAllowed(capability, enabled: previouslyAllowed.contains(capability))
            }
        }

        for capability in RemoteCapability.allCases {
            XCTAssertNotNil(
                store.validate(command: "echo hi", capability: capability),
                "\(capability) must be rejected when no capability is allowed")
        }
    }

    func testDisabledCapabilityIsRejected() {
        let wasAllowed = store.isAllowed(.execCommand)
        store.setAllowed(.execCommand, enabled: false)
        defer { store.setAllowed(.execCommand, enabled: wasAllowed) }

        XCTAssertNotNil(store.validate(command: "echo hi", capability: .execCommand))
    }
}

// MARK: - 版本特定测试

final class AppEnvironmentTests: XCTestCase {
    #if BETA
    func testPreviewIsBeta() {
        XCTAssertTrue(AppEnvironment.isBeta)
    }

    func testPreviewAppSupportFolderName() {
        XCTAssertEqual(AppEnvironment.appSupportFolderName, "RunProcess-Beta")
    }

    func testPreviewCustomPathEnabledDefaultsTrue() {
        UserDefaults.standard.removeObject(forKey: AppSettings.Keys.customPathEnabled)
        XCTAssertTrue(AppSettings.customPathEnabled)
    }
    #else
    func testReleaseIsNotBeta() {
        XCTAssertFalse(AppEnvironment.isBeta)
    }

    func testReleaseAppSupportFolderName() {
        #if DEBUG
        XCTAssertTrue(AppEnvironment.isDebug)
        XCTAssertEqual(AppEnvironment.appSupportFolderName, "RunProcess-Debug")
        #else
        XCTAssertFalse(AppEnvironment.isDebug)
        XCTAssertEqual(AppEnvironment.appSupportFolderName, "RunProcess")
        #endif
    }

    func testReleaseCustomPathAlwaysEnabled() {
        XCTAssertTrue(AppSettings.customPathEnabled)
    }
    #endif

    func testShellDefaultsToZsh() {
        XCTAssertEqual(AppSettings.resolvedShellPath, "/bin/zsh")
        XCTAssertTrue(AppSettings.isZshShell)
    }

    #if RUNPROCESS_TEST
    func testTestKeyPrefixIsIsolated() {
        XCTAssertTrue(AppSettings.Keys.sessionModeEnabled.hasPrefix("test."))
    }
    #endif
}

// MARK: - ScrollViewStyler

final class ScrollViewStylerTests: XCTestCase {

    private func allScrollViews(in view: NSView) -> [NSScrollView] {
        var result: [NSScrollView] = []
        if let scroll = view as? NSScrollView { result.append(scroll) }
        for sub in view.subviews { result += allScrollViews(in: sub) }
        return result
    }

    /// 窗口里嵌套的滚动视图（包括不直接用父链相连的）都要被修正。
    func testStylesEveryScrollViewInWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
            styleMask: [.titled], backing: .buffered, defer: false)

        let root = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        let outer = NSScrollView(frame: NSRect(x: 0, y: 0, width: 150, height: 150))
        outer.drawsBackground = true
        let inner = NSScrollView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        inner.drawsBackground = true
        outer.documentView = inner
        root.addSubview(outer)
        window.contentView = root

        ScrollViewStyler.styleAll(in: window)

        let found = allScrollViews(in: root)
        XCTAssertEqual(found.count, 2)
        for scroll in found {
            XCTAssertFalse(scroll.drawsBackground)
            XCTAssertFalse(scroll.contentView.drawsBackground)
            XCTAssertEqual(scroll.scrollerStyle, .overlay)
            XCTAssertTrue(scroll.autohidesScrollers)
        }
    }

    /// SwiftUI 的 ScrollView 也要能被找到并修正。
    func testStylesSwiftUIScrollView() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
            styleMask: [.titled], backing: .buffered, defer: false)
        let hosting = NSHostingView(
            rootView: ScrollView { Color.clear.frame(height: 1000) }
                .frame(width: 200, height: 150))
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))

        let scrolls = allScrollViews(in: hosting)
        XCTAssertFalse(scrolls.isEmpty, "SwiftUI ScrollView 应产生 NSScrollView")

        ScrollViewStyler.styleAll(in: window)

        for scroll in allScrollViews(in: hosting) {
            XCTAssertFalse(scroll.drawsBackground)
            XCTAssertEqual(scroll.scrollerStyle, .overlay)
        }
    }
}

// MARK: - CommandViewModel Cancellation

final class CommandViewModelCancellationTests: XCTestCase {

    func testCancelledExecutionKeepsCancelledMessageWhenHandlerFails() {
        let viewModel = CommandViewModel()
        var capturedCompletion: ((Result<String, Error>) -> Void)?
        viewModel.executeHandler = { _, _, _, _, _, _, completion in
            capturedCompletion = completion
        }
        viewModel.inputText = "sleep 5"

        let finished = expectation(description: "execute completion called")
        viewModel.executeCommand(useSudo: false, password: nil) { _ in finished.fulfill() }
        XCTAssertTrue(viewModel.isRunning)

        viewModel.cancelExecution()
        XCTAssertFalse(viewModel.isRunning)
        XCTAssertEqual(viewModel.outputText, NSLocalizedString("output.cancelled", comment: ""))

        let failure = NSError(
            domain: "RunProcess",
            code: 15,
            userInfo: [NSLocalizedDescriptionKey: "exit code 15"])
        capturedCompletion?(.failure(failure))

        wait(for: [finished], timeout: 2)
        XCTAssertEqual(viewModel.outputText, NSLocalizedString("output.cancelled", comment: ""))
    }

    func testStaleCompletionDoesNotOverwriteNewerExecution() {
        let viewModel = CommandViewModel()
        var capturedCompletions: [((Result<String, Error>) -> Void)] = []
        viewModel.executeHandler = { _, _, _, _, _, _, completion in
            capturedCompletions.append(completion)
        }
        viewModel.inputText = "sleep 5"

        let firstFinished = expectation(description: "first execute completion called")
        viewModel.executeCommand(useSudo: false, password: nil) { _ in firstFinished.fulfill() }

        let secondFinished = expectation(description: "second execute completion called")
        viewModel.executeCommand(useSudo: false, password: nil) { _ in secondFinished.fulfill() }

        let failure = NSError(
            domain: "RunProcess",
            code: 15,
            userInfo: [NSLocalizedDescriptionKey: "exit code 15"])
        capturedCompletions[0](.failure(failure))
        wait(for: [firstFinished], timeout: 2)
        XCTAssertEqual(viewModel.outputText, "")
        XCTAssertTrue(viewModel.isRunning)

        capturedCompletions[1](.success("fresh output"))
        wait(for: [secondFinished], timeout: 2)
        XCTAssertEqual(viewModel.outputText, "fresh output")
        XCTAssertFalse(viewModel.isRunning)
    }
}

// MARK: - Output SF Symbols

final class OutputTextRendererTests: XCTestCase {

    private func attachmentCount(in attributed: NSAttributedString) -> Int {
        var count = 0
        attributed.enumerateAttribute(
            .attachment,
            in: NSRange(location: 0, length: attributed.length),
            options: []
        ) { value, _, _ in
            if let attachment = value as? NSTextAttachment, attachment.image != nil {
                count += 1
            }
        }
        return count
    }

    func testFailureUsesSymbolAttachmentInsteadOfEmoji() {
        let rendered = OutputTextRenderer.render(
            "boom",
            status: .failure,
            explanation: nil,
            theme: ThemeStore.shared.theme
        )
        XCTAssertEqual(attachmentCount(in: rendered), 1)
        XCTAssertFalse(rendered.string.contains("❌"))
        XCTAssertTrue(rendered.string.contains("boom"))
    }

    func testExplanationUsesLightbulbAttachment() {
        let explanation = NSLocalizedString("error.explain.not.found", comment: "")
        let rendered = OutputTextRenderer.render(
            "boom\n\n\(explanation)",
            status: .failure,
            explanation: explanation,
            theme: ThemeStore.shared.theme
        )
        // 失败图标 + 解释灯泡。
        XCTAssertEqual(attachmentCount(in: rendered), 2)
        XCTAssertTrue(rendered.string.contains(explanation))
        XCTAssertFalse(rendered.string.contains("💡"))
    }

    func testTruncationWarningUsesWarningAttachment() {
        let warning = NSLocalizedString("output.truncated.warning", comment: "")
        let rendered = OutputTextRenderer.render(
            "partial output\n\(warning)",
            status: .normal,
            explanation: nil,
            theme: ThemeStore.shared.theme
        )
        XCTAssertEqual(attachmentCount(in: rendered), 1)
        XCTAssertTrue(rendered.string.contains(warning))
        XCTAssertFalse(rendered.string.contains("⚠"))
    }

    func testSuccessAndCancelledUseStatusSymbols() {
        let success = OutputTextRenderer.render(
            "done",
            status: .success,
            explanation: nil,
            theme: ThemeStore.shared.theme
        )
        XCTAssertEqual(attachmentCount(in: success), 1)

        let cancelled = OutputTextRenderer.render(
            "cancelled",
            status: .cancelled,
            explanation: nil,
            theme: ThemeStore.shared.theme
        )
        XCTAssertEqual(attachmentCount(in: cancelled), 1)
    }
}

// MARK: - Developer Settings

@MainActor
final class DeveloperSettingsTests: XCTestCase {

    func testWindowIdentifiersAreDistinct() {
        XCTAssertEqual(WindowID.developer, "developer")
        XCTAssertNotEqual(WindowID.developer, WindowID.settings)
        XCTAssertNotEqual(WindowID.developer, WindowID.help)
    }

    func testMenuModelOptionStateDefaultsOff() {
        let model = StatusMenuModel()
        XCTAssertFalse(model.optionHeld)
        model.optionHeld = true
        XCTAssertTrue(model.optionHeld)
    }

    func testDiagnosticItemsAndReportContainRuntimeInformation() {
        let items = DeveloperDiagnostics.buildItems() + DeveloperDiagnostics.runtimeItems()
        XCTAssertFalse(items.isEmpty)
        XCTAssertEqual(Set(items.map(\.id)).count, items.count)

        let report = DeveloperDiagnostics.report()
        for item in items {
            XCTAssertTrue(report.contains(item.title))
            XCTAssertTrue(report.contains(item.value))
        }
        XCTAssertFalse(items.contains { $0.id.lowercased().contains("plugin") })
    }

    func testDeveloperPathsMatchAppEnvironment() {
        XCTAssertEqual(
            DeveloperPaths.dataDirectory.lastPathComponent,
            AppEnvironment.appSupportFolderName)
        XCTAssertEqual(DeveloperPaths.themeFile.lastPathComponent, "theme.yml")
        XCTAssertEqual(DeveloperPaths.auditLog.lastPathComponent, "remote_audit.jsonl")
        XCTAssertEqual(DeveloperPaths.debugLog.path, "/tmp/runprocess-remote-debug.log")
        XCTAssertEqual(DeveloperPaths.developerTraceLog.path, "/tmp/runprocess-developer-trace.log")
        XCTAssertEqual(DeveloperPaths.pluginsDirectory.lastPathComponent, "Plugins")
        XCTAssertEqual(
            DeveloperPaths.pluginsDirectory.deletingLastPathComponent().standardizedFileURL,
            DeveloperPaths.dataDirectory.standardizedFileURL)
    }

    func testPluginContractIdentifiersRemainStable() {
        XCTAssertEqual(PluginArchitecture.contractVersion, 2)
        XCTAssertEqual(PluginArchitecture.manifestFilename, "plugin.yml")
        XCTAssertEqual(PluginArchitecture.pluginLanguage, "javascript")
        XCTAssertFalse(PluginArchitecture.isRuntimeAvailable)
        XCTAssertEqual(
            PluginExtensionPoint.allCases.map(\.rawValue),
            [
                "command.preprocess", "command.validate", "command.suggest", "command.resolve-route",
                "output.filter", "output.render", "error.explain", "error.recover",
                "alias.provide", "workflow.provide", "history.provide", "path.provide",
                "theme.provide", "settings.provide", "action.provide", "action.execute",
                "diagnostics.provide", "event.observe"
            ])
        XCTAssertEqual(Set(PluginExtensionPoint.allCases.map(\.id)).count,
                       PluginExtensionPoint.allCases.count)
        for point in PluginExtensionPoint.allCases {
            XCTAssertFalse(point.requiredPermissions.isEmpty)
        }
    }

    func testPluginManifestRoundTripsThroughCodable() throws {
        let manifest = PluginManifest(
            identifier: "com.example.demo",
            name: "Demo",
            version: "2.0.0",
            extensionPoints: [.commandPreprocessing, .outputRendering, .actionExecution],
            entryPoint: "dist/index.js",
            permissions: [.commandsRead, .commandsExecute, .storageRead, .storageWrite],
            description: "Demo plugin",
            author: "Example",
            homepage: "https://example.com/demo",
            license: "MIT"
        )
        let encoded = try JSONEncoder().encode(manifest)
        let decoded = try JSONDecoder().decode(PluginManifest.self, from: encoded)
        XCTAssertEqual(decoded, manifest)
        XCTAssertEqual(decoded.contractVersion, PluginArchitecture.contractVersion)
        XCTAssertEqual(decoded.entryPoint, "dist/index.js")
        XCTAssertEqual(decoded.permissions, [.commandsRead, .commandsExecute, .storageRead, .storageWrite])
    }

    func testPluginManifestDecodesVersionOneManifestWithDefaults() throws {
        let json = """
        {
          "contractVersion": 1,
          "identifier": "com.example.legacy",
          "name": "Legacy",
          "version": "1.0.0",
          "extensionPoints": ["command.preprocess"]
        }
        """
        let manifest = try JSONDecoder().decode(
            PluginManifest.self, from: Data(json.utf8))
        XCTAssertEqual(manifest.contractVersion, 1)
        XCTAssertEqual(manifest.extensionPoints, [.commandPreprocessing])
        XCTAssertEqual(manifest.permissions, [])
        XCTAssertNil(manifest.entryPoint)
        XCTAssertNil(manifest.description)
    }

    func testPluginRPCEnvelopesRoundTrip() throws {
        let request = PluginRPCRequest(
            id: "1",
            method: PluginHostMethod.storageWriteText.rawValue,
            params: .object([
                "relativePath": .string("config.json"),
                "text": .string("ok")
            ]))
        let requestData = try JSONEncoder().encode(request)
        let decodedRequest = try JSONDecoder().decode(PluginRPCRequest.self, from: requestData)
        XCTAssertEqual(decodedRequest, request)
        XCTAssertEqual(decodedRequest.jsonrpc, "2.0")

        let success = PluginRPCResponse.success(
            id: "1",
            result: .object([
                "ok": .bool(true),
                "count": .number(2),
                "items": .array([.null, .string("x")])
            ]))
        let successData = try JSONEncoder().encode(success)
        let decodedSuccess = try JSONDecoder().decode(PluginRPCResponse.self, from: successData)
        XCTAssertEqual(decodedSuccess, success)
        XCTAssertNotNil(decodedSuccess.result)
        XCTAssertNil(decodedSuccess.error)

        let failure = PluginRPCResponse.failure(
            id: "2",
            error: PluginRPCError(
                code: .permissionDenied,
                message: "Denied",
                data: .object(["permission": .string("storage.write")]))
        )
        let failureData = try JSONEncoder().encode(failure)
        let decodedFailure = try JSONDecoder().decode(PluginRPCResponse.self, from: failureData)
        XCTAssertEqual(decodedFailure, failure)
        XCTAssertEqual(decodedFailure.error?.code, PluginRPCErrorCode.permissionDenied.rawValue)

        let notification = PluginRPCNotification(
            method: "plugin.ready",
            params: .object(["plugin": .string("com.example.demo")]))
        let notificationData = try JSONEncoder().encode(notification)
        let decodedNotification = try JSONDecoder().decode(
            PluginRPCNotification.self, from: notificationData)
        XCTAssertEqual(decodedNotification, notification)
    }

    func testTypeScriptDeclarationMatchesSwiftCatalog() throws {
        let testFile = URL(fileURLWithPath: #filePath)
        let repoRoot = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let declaration = try String(
            contentsOf: repoRoot.appendingPathComponent("PluginAPI/runprocess-plugin-api.d.ts"),
            encoding: .utf8)

        func quotedValues(after marker: String) -> Set<String> {
            guard let start = declaration.range(of: marker) else { return [] }
            let remainder = declaration[start.upperBound...]
            guard let end = remainder.firstIndex(of: ";") else { return [] }
            let block = String(remainder[..<end])
            let regex = try! NSRegularExpression(pattern: "\"([^\"]+)\"")
            let matches = regex.matches(in: block, range: NSRange(block.startIndex..., in: block))
            return Set(matches.compactMap { match in
                Range(match.range(at: 1), in: block).map { String(block[$0]) }
            })
        }

        XCTAssertEqual(
            quotedValues(after: "export type PluginPermission ="),
            Set(PluginPermission.allCases.map(\.rawValue)))
        XCTAssertEqual(
            quotedValues(after: "export type PluginExtensionPoint ="),
            Set(PluginExtensionPoint.allCases.map(\.rawValue)))
        XCTAssertTrue(declaration.contains(
            "export type PluginContractVersion = \(PluginArchitecture.contractVersion);"))

        let handlersRegex = try NSRegularExpression(
            pattern: #"export interface PluginExtensionHandlers \{([\s\S]*?)\n\}"#)
        guard let handlersMatch = handlersRegex.firstMatch(
            in: declaration, range: NSRange(declaration.startIndex..., in: declaration)),
              let handlersRange = Range(handlersMatch.range(at: 1), in: declaration) else {
            XCTFail("PluginExtensionHandlers interface not found")
            return
        }
        let handlersBody = String(declaration[handlersRange])
        let handlerKeyRegex = try NSRegularExpression(pattern: #"(?m)^  "([^"]+)":"#)
        let handlerKeys = Set(handlerKeyRegex.matches(
            in: handlersBody, range: NSRange(handlersBody.startIndex..., in: handlersBody))
            .compactMap { match in
                Range(match.range(at: 1), in: handlersBody).map { String(handlersBody[$0]) }
            })
        XCTAssertEqual(handlerKeys, Set(PluginExtensionPoint.allCases.map(\.rawValue)))

        let hostRegex = try NSRegularExpression(
            pattern: #"export interface PluginHost \{([\s\S]*?)\n\}"#)
        guard let hostMatch = hostRegex.firstMatch(
            in: declaration, range: NSRange(declaration.startIndex..., in: declaration)),
              let hostRange = Range(hostMatch.range(at: 1), in: declaration) else {
            XCTFail("PluginHost interface not found")
            return
        }
        let hostBody = String(declaration[hostRange])
        let propertyRegex = try NSRegularExpression(
            pattern: #"readonly (\w+): (\w+);"#)
        let properties = propertyRegex.matches(
            in: hostBody, range: NSRange(hostBody.startIndex..., in: hostBody))
        XCTAssertEqual(properties.count, 23)

        var declaredMethods = Set<String>()
        for property in properties {
            guard let namespaceRange = Range(property.range(at: 1), in: hostBody),
                  let interfaceRange = Range(property.range(at: 2), in: hostBody) else {
                continue
            }
            let namespace = String(hostBody[namespaceRange])
            let interfaceName = String(hostBody[interfaceRange])
            let interfaceRegex = try NSRegularExpression(
                pattern: "export interface \(interfaceName) \\{([\\s\\S]*?)\\n\\}")
            guard let match = interfaceRegex.firstMatch(
                in: declaration, range: NSRange(declaration.startIndex..., in: declaration)),
                  let bodyRange = Range(match.range(at: 1), in: declaration) else {
                XCTFail("Interface \(interfaceName) not found")
                continue
            }
            let body = String(declaration[bodyRange])
            let methodRegex = try NSRegularExpression(
                pattern: #"(?m)^  ([A-Za-z_]\w*)(?:<[^>]*>)?\("#)
            for method in methodRegex.matches(
                in: body, range: NSRange(body.startIndex..., in: body)) {
                guard let nameRange = Range(method.range(at: 1), in: body) else { continue }
                declaredMethods.insert("\(namespace).\(body[nameRange])")
            }
        }

        let swiftMethods = Set(PluginHostMethod.allCases.map(\.rawValue))
        XCTAssertEqual(declaredMethods.count, 128)
        XCTAssertEqual(declaredMethods, swiftMethods)
    }

    func testDeveloperExecutionSettingsClampAndReset() {
        let originalTimeout = AppSettings.localCommandTimeout
        let originalMax = AppSettings.maxOutputSizeMB
        let originalDebugLog = AppSettings.remoteDebugLogEnabled
        defer {
            AppSettings.localCommandTimeout = originalTimeout
            AppSettings.maxOutputSizeMB = originalMax
            AppSettings.remoteDebugLogEnabled = originalDebugLog
        }

        AppSettings.localCommandTimeout = 0.2
        XCTAssertEqual(AppSettings.localCommandTimeout, 5)
        AppSettings.localCommandTimeout = 99999
        XCTAssertEqual(AppSettings.localCommandTimeout, 300)

        AppSettings.maxOutputSizeMB = 0
        XCTAssertEqual(AppSettings.maxOutputSizeMB, 1)
        AppSettings.maxOutputSizeMB = 500
        XCTAssertEqual(AppSettings.maxOutputSizeMB, 50)
        XCTAssertEqual(AppSettings.maxOutputSizeBytes, 50 * 1024 * 1024)

        AppSettings.resetDeveloperSettings()
        XCTAssertEqual(AppSettings.localCommandTimeout, 10)
        XCTAssertEqual(AppSettings.maxOutputSizeMB, 10)
        XCTAssertEqual(AppSettings.remoteDebugLogEnabled, AppEnvironment.isDebug)
    }

    func testRemoteDebugLogHonorsRuntimeToggle() throws {
        let original = AppSettings.remoteDebugLogEnabled
        defer {
            AppSettings.remoteDebugLogEnabled = original
            RemoteDebugLog.reset()
        }

        RemoteDebugLog.reset()
        AppSettings.remoteDebugLogEnabled = false
        RemoteDebugLog.write("hidden-entry")
        XCTAssertFalse(FileManager.default.fileExists(atPath: RemoteDebugLog.fileURL.path))

        AppSettings.remoteDebugLogEnabled = true
        RemoteDebugLog.write("visible-entry")
        let text = try String(contentsOf: RemoteDebugLog.fileURL, encoding: .utf8)
        XCTAssertTrue(text.contains("visible-entry"))
        XCTAssertFalse(text.contains("hidden-entry"))
    }

    func testAllSettingsKeysCoverPersistedPreferences() {
        let keys = AppSettings.Keys.all
        let expected = [
            AppSettings.Keys.sessionModeEnabled,
            AppSettings.Keys.defaultWorkingDirectory,
            AppSettings.Keys.mainUIMode,
            AppSettings.Keys.hideOnDeactivate,
            AppSettings.Keys.defaultSudo,
            AppSettings.Keys.launchAtLogin,
            AppSettings.Keys.hideWindowOnLaunch,
            AppSettings.Keys.explainErrors,
            AppSettings.Keys.updateChannel,
            AppSettings.Keys.customUpdateURL,
            AppSettings.Keys.shellPath,
            AppSettings.Keys.customPathEnabled,
            AppSettings.Keys.ptyEnabled,
            AppSettings.Keys.allowRemoteControl,
            AppSettings.Keys.remoteCommandTimeout,
            AppSettings.Keys.remoteMaxCommandTimeout,
            AppSettings.Keys.localCommandTimeout,
            AppSettings.Keys.maxOutputSizeMB,
            AppSettings.Keys.remoteDebugLogEnabled,
            AppSettings.Keys.ptyCols,
            AppSettings.Keys.ptyRows,
            AppSettings.Keys.remoteWebSocketPort,
            AppSettings.Keys.remotePairingPort,
            AppSettings.Keys.remoteHeartbeatInterval,
            AppSettings.Keys.remoteHeartbeatTimeout,
            AppSettings.Keys.remoteMaxOutputMB,
            AppSettings.Keys.remoteFileMaxMB,
            AppSettings.Keys.traceCommandPreprocessing,
            AppSettings.Keys.traceSuggestions,
            AppSettings.Keys.traceOutputRendering,
            AppSettings.Keys.traceErrorExplanation
        ]
        for key in expected {
            XCTAssertTrue(keys.contains(key), "Missing key: \(key)")
        }
        XCTAssertEqual(Set(keys).count, keys.count)
        XCTAssertTrue(keys.allSatisfy { $0.hasPrefix(AppEnvironment.userDefaultsKeyPrefix) })
    }

    func testAdvancedLowLevelSettingsClampAndReset() {
        let originals = (
            cols: AppSettings.ptyCols,
            rows: AppSettings.ptyRows,
            wsPort: AppSettings.remoteWebSocketPort,
            pairingPort: AppSettings.remotePairingPort,
            heartbeat: AppSettings.remoteHeartbeatInterval,
            heartbeatTimeout: AppSettings.remoteHeartbeatTimeout,
            outputMB: AppSettings.remoteMaxOutputMB,
            fileMB: AppSettings.remoteFileMaxMB
        )
        defer {
            AppSettings.ptyCols = originals.cols
            AppSettings.ptyRows = originals.rows
            AppSettings.remoteWebSocketPort = originals.wsPort
            AppSettings.remotePairingPort = originals.pairingPort
            AppSettings.remoteHeartbeatInterval = originals.heartbeat
            AppSettings.remoteHeartbeatTimeout = originals.heartbeatTimeout
            AppSettings.remoteMaxOutputMB = originals.outputMB
            AppSettings.remoteFileMaxMB = originals.fileMB
        }

        AppSettings.ptyCols = 1
        XCTAssertEqual(AppSettings.ptyCols, 20)
        AppSettings.ptyCols = 999
        XCTAssertEqual(AppSettings.ptyCols, 200)
        AppSettings.ptyRows = 1
        XCTAssertEqual(AppSettings.ptyRows, 5)
        AppSettings.ptyRows = 999
        XCTAssertEqual(AppSettings.ptyRows, 80)
        AppSettings.remoteWebSocketPort = 80
        XCTAssertEqual(AppSettings.remoteWebSocketPort, 1024)
        AppSettings.remoteWebSocketPort = 99999
        XCTAssertEqual(AppSettings.remoteWebSocketPort, 65535)
        AppSettings.remoteHeartbeatInterval = 1
        XCTAssertEqual(AppSettings.remoteHeartbeatInterval, 5)
        AppSettings.remoteHeartbeatInterval = 999
        XCTAssertEqual(AppSettings.remoteHeartbeatInterval, 120)
        AppSettings.remoteHeartbeatTimeout = 1
        XCTAssertEqual(AppSettings.remoteHeartbeatTimeout, 10)
        AppSettings.remoteHeartbeatTimeout = 999
        XCTAssertEqual(AppSettings.remoteHeartbeatTimeout, 180)
        AppSettings.remoteMaxOutputMB = 0
        XCTAssertEqual(AppSettings.remoteMaxOutputMB, 1)
        AppSettings.remoteFileMaxMB = 999
        XCTAssertEqual(AppSettings.remoteFileMaxMB, 50)

        AppSettings.resetDeveloperSettings()
        XCTAssertEqual(AppSettings.ptyCols, 80)
        XCTAssertEqual(AppSettings.ptyRows, 24)
        XCTAssertEqual(AppSettings.remoteWebSocketPort, 52731)
        XCTAssertEqual(AppSettings.remotePairingPort, 52732)
        XCTAssertEqual(AppSettings.remoteHeartbeatInterval, 20)
        XCTAssertEqual(AppSettings.remoteHeartbeatTimeout, 60)
        XCTAssertEqual(AppSettings.remoteMaxOutputMB, 8)
        XCTAssertEqual(AppSettings.remoteFileMaxMB, 8)
    }

    func testDeveloperTraceSettingsPersistAndReset() {
        let originals = DeveloperTraceCategory.allCases.map {
            AppSettings.developerTraceEnabled($0)
        }
        defer {
            for (category, enabled) in zip(DeveloperTraceCategory.allCases, originals) {
                AppSettings.setDeveloperTraceEnabled(enabled, for: category)
            }
        }

        for category in DeveloperTraceCategory.allCases {
            AppSettings.setDeveloperTraceEnabled(true, for: category)
            XCTAssertTrue(AppSettings.developerTraceEnabled(category))
        }

        AppSettings.resetDeveloperSettings()
        for category in DeveloperTraceCategory.allCases {
            XCTAssertFalse(AppSettings.developerTraceEnabled(category))
        }
    }

    func testDeveloperTraceLogWritesOnlyEnabledMetadata() throws {
        let originals = DeveloperTraceCategory.allCases.map {
            AppSettings.developerTraceEnabled($0)
        }
        defer {
            for (category, enabled) in zip(DeveloperTraceCategory.allCases, originals) {
                AppSettings.setDeveloperTraceEnabled(enabled, for: category)
            }
            DeveloperTraceLog.reset()
        }

        DeveloperTraceLog.reset()
        for category in DeveloperTraceCategory.allCases {
            AppSettings.setDeveloperTraceEnabled(false, for: category)
        }
        DeveloperTraceLog.record(.commandPreprocessing, "changed=true inputLength=3")
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: DeveloperTraceLog.fileURL.path))

        AppSettings.setDeveloperTraceEnabled(true, for: .commandPreprocessing)
        DeveloperTraceLog.record(.commandPreprocessing, "changed=true inputLength=3")
        DeveloperTraceLog.record(.suggestions, "results=4")
        let text = try String(contentsOf: DeveloperTraceLog.fileURL, encoding: .utf8)
        XCTAssertTrue(text.contains("[developer.trace.commandPreprocessing]"))
        XCTAssertTrue(text.contains("changed=true inputLength=3"))
        XCTAssertFalse(text.contains("[developer.trace.suggestions]"))

        DeveloperTraceLog.reset()
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: DeveloperTraceLog.fileURL.path))
    }
}
