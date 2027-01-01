# Development Guide

> English · [简体中文](Docs/zh-Hans/DEVELOPMENT.zh-Hans.md) · [繁體中文](Docs/zh-Hant/DEVELOPMENT.zh-Hant.md)

This guide covers the codebase, build and test setup, conventions, and release steps. For contribution flow and project scope, see [CONTRIBUTING.md](CONTRIBUTING.md). For the remote protocol wire format, see [Remote Protocol v2](Docs/en/Remote-Protocol.md).

## Project Layout

```
RunProcess/
├── App/          App entry, sessions, App Intents
├── ViewModels/   CommandViewModel (input, output, completion, history, errors)
├── Views/        ContentView, RunTextField, OutputTextView, Settings, Help
├── Models/       History, aliases, workflows, paths, remote hosts/pairing/policy
├── Plugins/      Reserved plugin contracts and identifiers (no runtime yet)
├── Services/     Execution, persistent shell, remote server/client
├── Utils/        AppSettings, ANSIParser, ShellQuoting, Keychain, helpers
└── Resources/    Localization and assets
RunProcessTests/  Unit tests and remote protocol tests
Docs/             Protocol docs, release notes, translations
PluginAPI/        TypeScript plugin API declaration (reserved, no runtime)
```

## Architecture

### App lifecycle and windows

`RunProcessApp` owns the `MenuBarExtra`, Settings/Help scenes, and `AppDelegate`. The app runs as a menu bar accessory (`.accessory`) and registers the global hotkey. The local key monitor handles `⌘W/⌘N/⌘,/⌘H/⌘R/⌘//⌘U/⌘Q`. `AppDelegate` also handles Bonjour discovery, Sparkle updates, notifications for remote pairing codes, and launching `RemoteServerManager` when remote control is enabled.

Each window is a `Session` holding its own `CommandViewModel`, `SudoAuthManager`, optional `PersistentShell`, and active process handles. `SessionManager` keeps strong references to live sessions. Don't create retain cycles between a window, its view model, and the suggestion panel.

### Command execution

`CommandViewModel.executeCommand` preprocesses local commands (`.app` paths, custom paths, workflows, aliases), records history, then routes through `Session.execute`:

- **Remote host** selected → `RemoteExecutor` over the encrypted link; PTY mode or `⌘I` asks the host to execute in a pseudo-terminal
- **Forced PTY** (`⌘I`) or **PTY mode** enabled → `PTYCommandRunner` on the local path, running commands in a pseudo-terminal
- **sudo** → `SudoAuthManager` (password stays in memory)
- **Session mode** (zsh) → `PersistentShell`
- **Default** → `Process` with the selected shell, custom PATH injection, timeout, and process-group kill

When PTY mode is off and no PTY execution is forced, foreground interactive commands are rejected with `error.interactive.command`. Cancellation follows the same routes, including cancelling an active PTY execution. `CommandExecutor` is the shared execution service used by background/Intent flows and supports independent per-execution cancellation. `ANSIParser` renders colors; `ErrorClassifier` explains common failures; `CommandPreprocessor` detects interactive commands.

### PTY and interactive terminal

PTY mode is configured independently under Settings → Session. Local commands run in a pseudo-terminal through `PTYCommandRunner`; in Session mode the persistent zsh itself can also run inside a PTY. Remote commands can use PTY too: `RemoteExecutor` sends `usePTY` in the `exec-v2` request, the host runs `PTYCommandRunner`, and `RemoteClient` forwards terminal input/resize as `pty-input` / `pty-resize` custom messages over the encrypted channel. `TerminalInteractionDetector` watches output for non-SGR terminal control sequences and switches unlisted TUI/CLI tools into the interactive terminal at runtime. `TerminalEmulator` maintains the VT100/xterm screen (alternate screen, scroll regions, wide characters, UTF-8 splits, 256/truecolor, DEC graphics), and `TerminalView` forwards keyboard/IME input, paste, and resize (`TIOCSWINSZ` + `SIGWINCH`). `⌘I` forces the current command into PTY mode, or toggles focus between the terminal and the RunProcess input while a terminal is active.

### Remote control

The host side lives in `Services/RemoteServerManager.swift`: it serves the WebSocket endpoint on port 52731, the HTTP pairing endpoint on port 52732, advertises via Bonjour `_runprocess._tcp`, enforces capabilities/blocked words/timeouts, streams output, and writes the audit log. Pairing v2 is implemented in `Models/RemotePairingV2.swift` (HKDF key derivation, HMAC proof, AES-256-GCM token wrapping). The client side (`RemoteClient`, `RemoteExecutor`, `RemoteConnectionManager`) keeps one encrypted channel per host with heartbeat and reconnect support. See [Remote Protocol v2](Docs/en/Remote-Protocol.md) before changing any wire format.

### Persistence

YAML stores use Yams and live under the app support directory (`AppEnvironment.appSupportFolderName`): `RunProcess` for stable, `RunProcess-Beta` for Preview, and `RunProcess-Debug` for Debug builds (so debugging never touches stable user data; Debug also uses the `test.` UserDefaults prefix and the `com.runprocess.remote.debug` Keychain service). `AppSettings` wraps `UserDefaults`; the Preview build uses the `beta.` key prefix. Older JSON files migrate automatically.

### App Intents

`RunCommandIntent`, `RemoteIntents`, and related intents expose command execution, history search, alias management, and remote commands to Shortcuts and Siri.

### Plugin contracts (reserved)

`RunProcess/Plugins/PluginContracts.swift` and `RunProcess/Plugins/PluginRPC.swift` are the compatibility boundary for a future JavaScript/TypeScript plugin host. `PluginAPI/runprocess-plugin-api.d.ts` is the TypeScript declaration for plugin authors: contract version `2` defines the manifest (`plugin.yml`, including `entryPoint`, permissions, and extension points), 43 permissions, 18 extension points, 23 host service namespaces (128 methods), extension handler signatures, and JSON-RPC 2.0 request/response/notification envelopes. `PluginHostMethod` mirrors the host method catalog on the Swift side. The declaration and Swift code are contracts only: nothing reads manifests, loads or installs JavaScript, invokes handlers, or serves RPC calls yet. `testTypeScriptDeclarationMatchesSwiftCatalog` keeps the TypeScript and Swift catalogs aligned.

Plugin storage is reserved per channel at `<Application Support>/<appSupportFolderName>/Plugins` (`DeveloperPaths.pluginsDirectory`); the directory is not created until a future plugin feature needs it. The developer UI and diagnostic report intentionally do not expose plugin contracts yet; no plugin-related screen or status item should be shown before a runtime exists. Keep existing identifiers stable within a contract version and increment `PluginArchitecture.contractVersion` before breaking the manifest shape, permission identifiers, host method names, or extension-point identifiers. TypeScript plugins compile to JavaScript and will cross the host boundary through JSON-RPC; host services are exposed as typed namespaces, gated by manifest permissions.

## Setup

Requirements:

- macOS 14.5 or later
- Xcode 16.0 or later
- Swift 5.9+ (bundled with Xcode)

CI runs on the `macos-26` runner (arm64) with its default Xcode 26. A manual run from the Actions page can switch to the macOS 27 runner (`xcode-27`) and/or pin a specific Xcode version. Preview/Beta features may require a newer Xcode than the minimum; Xcode 16.0 is sufficient for stable-only changes.

```bash
git clone https://github.com/CaoHaoran-Dev/RunProcess.git
cd RunProcess
open RunProcess.xcodeproj
```

In Xcode, select the `RunProcess` scheme, then build (`⌘B`) and run (`⌘R`). The app launches as a menu bar accessory — look for the `❯_` icon. Debug builds keep data in `RunProcess-Debug/`. For Preview/Beta work, use the `RunProcess Preview` scheme (compiled with `BETA`, data in `RunProcess-Beta/`).

### Dependencies

Managed via Swift Package Manager and resolved automatically on first build:

- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) – global hotkey
- [RemoteLinkKit](https://github.com/CaoHaoran-Dev/RemoteLinkKit) – remote connection and protocol
- [Sparkle](https://sparkle-project.org) – updates
- [Yams](https://github.com/jpsim/Yams) – YAML parsing

## Testing

There are two test targets tied to the two schemes. `RemoteConnectionTests` imports `RunProcess_Preview` and only compiles under the Preview scheme.

Stable (`RunProcessTests`):

```bash
xcodebuild test \
  -project RunProcess.xcodeproj \
  -scheme RunProcess \
  -destination "platform=macOS,arch=arm64" \
  CODE_SIGNING_ALLOWED=NO
```

Preview/Beta (`RunProcessPreviewTests`):

```bash
xcodebuild test \
  -project RunProcess.xcodeproj \
  -scheme "RunProcess Preview" \
  -destination "platform=macOS,arch=arm64" \
  CODE_SIGNING_ALLOWED=NO
```

Run one test class with `-only-testing`:

```bash
xcodebuild test \
  -project RunProcess.xcodeproj \
  -scheme RunProcess \
  -destination "platform=macOS,arch=arm64" \
  -only-testing:RunProcessTests/ShellQuotingTests \
  CODE_SIGNING_ALLOWED=NO
```

CI builds both schemes in Release and tests them in Debug for every PR.

## Debugging

- **Crash logs**: `~/Library/Logs/DiagnosticReports/`, files starting with `RunProcess-`
- **Remote logs**: Console.app lines from RunProcess; remote logs carry tags such as `[Server]`, `[Remote]`, `[Pair]`, and `[Session.execute]`
- **Remote debug file**: DEBUG builds append to `/tmp/runprocess-remote-debug.log` (`RemoteDebugLog`)
- **Developer stage trace**: `/tmp/runprocess-developer-trace.log`, enabled per stage under Development & Debug → Debug Tools → Stage Tracing; it records metadata only, never command text, paths, or output content
- **Test environment flag**: test targets define `RUNPROCESS_TEST` (`AppEnvironment.isTest`); Preview defines `BETA`
- **Notification icon cache**: when the bundled `AppIcon.icns` hash changes, `AppIconCacheRefresher` re-registers the bundle, clears the user IconServices index, and restarts `iconservicesagent` / `NotificationCenter` once (the hash is kept in `appIcon.cacheHash.v1`). The Debug configuration also defines `RUNPROCESS_TEST`, so tests are detected with `XCTestConfigurationFilePath` instead

Re-run the last command with `⌘R`; drag a file into the input to insert its escaped path.

## Code Style

### General

- Follow the existing style; match nearby code when in doubt
- Prefer clarity over cleverness; keep functions small and focused
- Comment non-obvious logic; skip obvious comments

### Swift

- **Line length**: 120-character target, 150 hard limit
- **Naming**: `UpperCamelCase` for types, `lowerCamelCase` for members
- **Access control**: `private` by default, widen only when needed
- **Optionals**: avoid force unwrap (`!`) except where invariants are obvious
- **Concurrency**: mark data types `nonisolated` when used off the main actor; use `@MainActor` for UI

### SwiftUI

- One view per file when possible
- Extract subviews instead of deep `body` nesting
- `@State` for view-local state, `@ObservedObject` for shared models
- Prefer `.sheet(item:)` over `.sheet(isPresented:)` when content depends on optional data
- Settings content follows the window width: don't add a fixed max width or fixed-width controls; the window minimum is 620 pt with the sidebar and 460 pt in detail-only mode
- UI-driven `ThemeStore` mutations go through the deferred helpers in `AppearancePane` / `ThemePaletteView` — publishing during a SwiftUI view update triggers the “Publishing changes from within view updates” warning

### Localization

**All user-facing strings must be localized.**

- Use `NSLocalizedString("key", comment: "")`
- Add every key to every file under `RunProcess/Resources/Localizable/*.lproj/Localizable.strings` (`en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `fr`, `de`, `es`)
- Group keys by feature (e.g. `settings.aliases.*`)
- Save `.strings` files as **UTF-8 without BOM**

A missing key does **not** fail the build — the app displays the raw key at runtime. Check all localization files manually before submitting.

To add a language, create `<code>.lproj/Localizable.strings` using a standard [BCP 47](https://en.wikipedia.org/wiki/IETF_language_tag) code (e.g. `ja`, `de`, `fr`), copy the English file, translate values only, and test by switching the system language.

### Comments

Most of the codebase uses Chinese comments. Comments in any language are fine; reviewers can read both.

## Data Files

Stable build (`~/Library/Application Support/RunProcess/`):

```
├── aliases.yml      # command aliases
├── history.yml      # command history (max 500 entries)
└── paths.yml        # custom executable search paths
```

Preview/Beta (`RunProcess-Beta/`) adds:

```
├── workflows.yml         # multi-line scripts
├── remote_hosts.yml      # remote hosts this Mac can control
├── paired_clients.yml    # clients paired to this Mac
├── remote_access.yml     # capabilities + blocked words
└── remote_audit.jsonl    # remote execution audit log
```

### Appearance theme (`Preferences/`)

The Appearance settings write a single theme file:

```
Preferences/
├── theme.yml               # active theme (window, text, ANSI colors, layout)
├── .theme-selection        # id of the explicitly selected preset (for identical presets)
├── Themes/<name>/theme.yml # saved or imported preset
├── Themes/<name>/Backgrounds/<uuid>.<ext> # preset background image
├── Themes/<name>/info.yml  # optional author/version/description metadata
└── Current/Backgrounds/<uuid>.<ext> # background of an unsaved active theme
```

`ThemeStore` owns the file (`RunProcess/Models/ThemeStore.swift`). It migrates the old `appearance.style`, `output.colorsEnabled`, and `outputColorScheme` defaults on first launch, debounces saves, keeps a backup when `theme.yml` cannot be parsed, and treats `theme.yml` as the source of truth afterwards. The `.theme-selection` sidecar records which preset was explicitly chosen so presets with identical content remain individually selectable; it falls back to content matching if missing or stale. Theme colors are `#RRGGBB`; unknown or out-of-range values fall back to defaults. Each user preset is a folder containing `theme.yml`, its background image under `Backgrounds/`, and an optional `info.yml`. The active theme references a preset’s `Backgrounds/<uuid>.<ext>` directly instead of copying it; only an unsaved theme’s own background lives in `Current/Backgrounds/`. The old root `Preferences/Backgrounds/` is migrated and removed. Export packs the theme folder as a zip archive named `.rtp` (RunProcess Theme Package); the advanced export options can include `info.yml` with author, version, description, homepage, and license. Legacy flat `<name>.yml` presets are migrated automatically, and legacy YAML imports remain supported.

When changing a schema: keep old data readable, test migration with a real old file, never silently discard user data, and update this section if you add a file.

## Release Process (maintainers)

1. Update `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist`
2. Update the README if features changed
3. Commit with `Release vX.Y.Z`
4. Tag `vX.Y.Z` with an annotated tag and push it
5. Create a GitHub Release: title `RunProcess vX.Y.Z`, bilingual notes (English first, then Chinese), and attach `RunProcess.zip`
6. Archive with `xcodebuild archive`. Notarize if credentials are available; current public releases are **not** notarized, so users must use "Open Anyway" on first launch
