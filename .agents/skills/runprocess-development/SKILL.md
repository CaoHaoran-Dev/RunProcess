---
name: runprocess-development
description: Develop, fix, and verify the RunProcess macOS app (Swift/SwiftUI + AppKit). Use when changing command execution, sessions, sudo, the persistent shell, remote control, settings, persistence, localization, or when running its Xcode build and tests.
license: MIT
compatibility: Requires macOS 14.5+ and Xcode 16.0+.
---

# RunProcess development

## Scope

- Foreground interactive commands are supported through PTY mode (`AppSettings.ptyEnabled`) or when forced with `⌘I`; when PTY is off they are still rejected by `CommandPreprocessor.isInteractive`.
- Out of scope: cloud sync, commercialization (ads/subscriptions/paid features), user accounts, telemetry.
- Never log or commit passwords, tokens, pairing codes, or Keychain contents.

## Where things live

- App lifecycle, windows, hotkeys, Bonjour, updates: `RunProcess/App/RunProcessApp.swift`, `App/SessionManager.swift`
- One window per `Session`; execution routing: `RunProcess/App/Session.swift` (remote → sudo → persistent shell → default `Process`)
- Input, preprocessing, history, completion, errors: `RunProcess/ViewModels/CommandViewModel.swift`
- Persistent zsh session: `RunProcess/Services/PersistentShell.swift`
- Shared background executor: `RunProcess/Services/CommandExecutor.swift`
- PTY command execution, interaction detection, terminal screen emulation, terminal view: `RunProcess/Services/PTYCommandRunner.swift`, `Services/TerminalInteractionDetector.swift`, `Utils/TerminalEmulator.swift`, `Views/TerminalView.swift`
- Sudo: `RunProcess/Services/SudoAuthManager.swift`
- Remote host/client: `RunProcess/Services/RemoteServerManager.swift`, `RemoteClient.swift`, `RemoteExecutor.swift`, `Models/RemotePairingV2.swift`
- Remote wire format: `Docs/en/Remote-Protocol.md` (read before changing pairing/messages/policy)
- Settings keys and stored data: `RunProcess/Utils/AppSettings.swift`, `RunProcess/Models/*Store.swift`
- Tests: `RunProcessTests/RunProcessTests.swift`, `RemoteV2Tests.swift`, `RemoteConnectionTests.swift`

## Build and test

```bash
# Build
xcodebuild build \
  -project RunProcess.xcodeproj \
  -scheme RunProcess \
  -configuration Release \
  -destination "platform=macOS" \
  CODE_SIGNING_ALLOWED=NO

# Stable tests
xcodebuild test \
  -project RunProcess.xcodeproj \
  -scheme RunProcess \
  -destination "platform=macOS,arch=arm64" \
  CODE_SIGNING_ALLOWED=NO

# Preview tests (includes RemoteConnectionTests)
xcodebuild test \
  -project RunProcess.xcodeproj \
  -scheme "RunProcess Preview" \
  -destination "platform=macOS,arch=arm64" \
  CODE_SIGNING_ALLOWED=NO
```

Add `-only-testing:RunProcessTests/<ClassName>` to narrow a run. Add tests for preprocessing/classification changes in `RunProcessTests.swift`; add protocol tests in `RemoteV2Tests.swift` / `RemoteConnectionTests.swift`. Don't remove failing tests or suppress warnings.

## Localization

All user-facing strings use `NSLocalizedString("feature.key", comment: "")`. Add every key to **all eight** files under `RunProcess/Resources/Localizable/*.lproj/Localizable.strings`: `en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `fr`, `de`, `es`. Save as UTF-8 without BOM. A missing key does not fail the build — it shows the raw key at runtime.

## Gotchas

- Keep all four execution routes and their cancellation paths consistent. On timeout/cancel kill the whole process group (`setpgid` + `kill(-pid, …)`), not just the shell.
- Quote custom PATH entries and paths safely; follow `ShellQuoting` and existing escaping.
- Avoid retain cycles between `Session`, `CommandViewModel`, and `SuggestionPanel`; close suggestions before session teardown.
- Update UI state on the main queue; don't block the main thread waiting on a process.
- Preview build uses the `BETA` flag, `RunProcess-Beta/` data directory, and `beta.` UserDefaults prefix (`AppSettings.keyPrefix`). Debug builds use `RunProcess-Debug/`, the `test.` UserDefaults prefix (`RUNPROCESS_TEST`), and the `com.runprocess.remote.debug` Keychain service so they never touch stable data.
- Remote protocol is v2; don't downgrade to v1. Root execution still requires host-side capability. Never weaken blocked-word checks, audit logging, or Keychain handling.
- Schema changes must keep old data readable, migrate old JSON automatically, and never silently drop user data.
- CI triggers on `main` and `master` only. `nightly.yml` uses GitHub's best-effort `schedule` at 14:00 UTC (22:00 Beijing); don't add `dev` branch config.
- Keep English docs and `Docs/zh-Hans/` + `Docs/zh-Hant/` translations in sync, and check relative links.

## Workflow

1. Read the relevant files (and `DEVELOPMENT.md` for architecture) before editing.
2. Make a focused change matching nearby style.
3. Build and run the affected test schemes.
4. Update all localization files for new user-facing strings; update docs/links if behavior changed.
5. **每次修改完成后都 commit**（用户明确要求不要提交的除外），message 沿用仓库现有 `<type>(<scope>): ...` 风格。
6. Report files changed, verification run, and any remaining risk.
