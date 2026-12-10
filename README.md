# RunProcess

> A Spotlight-style command launcher for macOS with a translucent interface and menu bar integration.
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Images/RunProcessDemo-Dark.png">
  <img alt="RunProcess Image" src="Images/RunProcessDemo-Light.png">
</picture>

> English · [简体中文](Docs/zh-Hans/README.zh-Hans.md) · [繁體中文](Docs/zh-Hant/README.zh-Hant.md)

---

## Overview

RunProcess is a lightweight macOS application that provides a quick command execution interface inspired by the Windows Run dialog. It combines the power of a shell (`/bin/zsh` by default) with a polished, modern interface that remains accessible from the menu bar at all times.

---

## Features

- **Command Execution** — Execute any shell command with real-time output display
- **ANSI Colors** — Full support for 8/16/256 colors and 24-bit truecolor. Output from `git status`, `ls -G`, `grep --color`, etc. is rendered with proper colors
- **Tab Completion** — Auto-complete aliases, command history, system commands, and file paths
- **Command History** — Navigate previous commands with `↑` / `↓`, ranked by frecency (frequency × recency)
- **History Search** — Press `⌘H` to fuzzy-search the entire history
- **Aliases** — Define short names like `gs` → `git status`; they appear first in completion
- **Custom Paths** — Add folders like `/Applications` or `~/bin`. Command-line tools found there can be run by name; `.app` bundles can be launched by name (e.g. `Safari`)
- **Drag & Drop** — Drag files from Finder to automatically populate file paths with proper escaping
- **Root Privileges** — Execute commands with `sudo` via a secure password dialog. The password is used only in memory during execution and is never stored or logged
- **Default Sudo** — Optionally lock the main window into "run as root" mode
- **Global Hotkey** — Show or hide the window from anywhere with `⌘⌥R` (customizable in Settings)
- **Menu Bar Integration** — Access from the menu bar; the Dock icon is hidden
- **Multiple Appearance Modes** — None, Frosted Glass, and Liquid Glass (macOS 26 and later). Applies to the main window, Settings, Help, About, and dialogs
- **Interface Modes** — Choose between Classic and Lite UI styles
- **Floating Window** — Spotlight-style floating window with smooth width animation
- **Multi-line Input** — Support for multi-line commands with `Shift+Enter`
- **Multiple Windows** — Each window is an independent session
- **Session Mode (Optional)** — Persistent shell; `cd` and `export` persist across commands
- **Custom Shell** — Select your preferred shell in settings (Session mode and custom PATH require `zsh`)
- **Custom Working Directory** — Configure the default working directory for new windows
- **Error Explanations** — Appends human-readable explanations for common command failures
- **Automatic Hide on Deactivate** — Windows hide automatically when the application loses focus
- **In-app Help** — Sidebar-based help window, styled like macOS Help Viewer
- **App Intents** — Supports macOS Shortcuts, Siri, and Spotlight for running commands, searching history, and adding aliases
- **Remote Execution** — Pair another Mac and run commands, workflows, and sudo there; connections are persistent and streamed, the host owns execution settings (shell, working directory, PATH, timeout) and enforces per-capability permissions, blocked words and an audit log
- **Workflows** — Multi-line scripts stored in `workflows.yml`, triggered by a short name
- **Localization** — English, Simplified Chinese, Traditional Chinese

---

## Usage

Open the application, click the ⚡ icon in the menu bar, type a command, and press `Enter`.

| Input | Result |
| :--- | :--- |
| `ls ~/Downloads` | List files |
| `open .` | Open the current directory in Finder |
| `git status` | Show Git status (with colors) |
| `/System/Applications/Calculator.app` | Automatically prefixed with `open`, launches Calculator |

---

## Keyboard Shortcuts

| Key | Action |
| :--- | :--- |
| `⌘⌥R` | Show or hide the window globally (customizable in Settings) |
| `⌘U` | Check for Updates |
| `⌘N` | New window |
| `⌘H` | Open command history search |
| `⌘R` | Re-run last command |
| `⌘,` | Open Settings |
| `⌘/` | Open Help |
| `⌘W` | Hide window |
| `⌘Q` | Quit |
| `Enter` | Execute |
| `Shift + Enter` | Newline |
| `Tab` | Completion popup |
| `↑` / `↓` | Command history navigation |

---

## Appearance & Interface

### Interface Modes

In **Settings → Appearance → Interface Mode**, you can choose how the main window looks:

- **Classic** — The standard window showing the input field, sudo toggle, and output area.
- **Lite** — A minimal, Spotlight-style single-line input that expands smoothly only when there is output.

*Note: Changes to the Interface Mode take effect in newly opened windows.*

### Appearance Styles

Three appearance modes are available in **Settings → Appearance**:

| Mode | Description | Availability |
| :--- | :--- | :--- |
| None | Solid system window background | macOS 13.0 and later |
| Frosted Glass | `NSVisualEffectView` blur | macOS 13.0 and later |
| Liquid Glass | Native Liquid Glass material | macOS 26 and later |

The default is Frosted Glass on macOS 15 and earlier, and Liquid Glass on macOS 26 and later. The Liquid Glass option is hidden on systems that do not support it.

---

## Window Behavior

By default, all windows hide automatically when the application loses focus, matching the behavior of Spotlight. This can be disabled in **Settings → General**.

---

## Session Mode

Enable in **Settings → Session**. This only affects newly opened windows.

In session mode, each window maintains a long-running shell process (requires `zsh`). Commands such as `cd` and `export` persist across subsequent commands within the same window, providing behavior closer to a real terminal.

The window title in session mode displays `RunProcess - Session — <current directory>`.

| Behavior | Non-session | Session |
| :--- | :--- | :--- |
| After `cd` | Still in the default working directory | Switched to the new directory |
| After `export` | Environment variable is lost | Environment variable is retained |
| Startup overhead | A new shell per command | One shell, reused |
| Isolation | Fully isolated | Shared state within the session |

---

## Command History

Every executed command is recorded. The history powers two features:

- **`↑` / `↓` navigation** — ranked by frecency: frequently used and recently used commands rise to the top
- **`⌘H` search** — fuzzy matching across the whole history (`gst` matches `git status`)

History is stored at:
`~/Library/Application Support/RunProcess/history.yml`

*(For the Beta/Preview version, the folder is `RunProcess-Beta`)*

Maximum 500 entries. The oldest least-recently-used entries are pruned first.

Clear all history from the menu bar: **Clear Command History**.

---

## Aliases

Aliases let you define short names for frequently used commands. They rank above everything else in the completion popup.

Built-in examples:

| Alias | Expands to |
| :--- | :--- |
| `gs` | `git status` |
| `gp` | `git pull --rebase` |
| `ll` | `ls -lah` |
| `serve` | `python3 -m http.server 8000` |

Custom aliases live in:
`~/Library/Application Support/RunProcess/aliases.yml`

Format:

```yml
aliases:
  - name: gs
    expansion: git status
  - name: serve
    expansion: python3 -m http.server 8000
```

Restart the app after editing.

---

## Paths

**Settings → Paths** has two sections.

### Default Working Directory

Configure the working directory for new windows. If not set, the user's home directory is used. Only affects newly opened windows.

If the configured path no longer exists, the application falls back to the home directory and displays a warning in Settings.

### Custom Paths

Add folders whose command-line tools and `.app` bundles can be run by name.

| Input | Runs |
| :--- | :--- |
| `myscript` (in `~/bin`, which is added here) | `~/bin/myscript` |
| `fastfetch` (installed via Homebrew) | `/opt/homebrew/bin/fastfetch` |
| `Safari` (`/Applications` added here) | `/Applications/Safari.app` |

Folders here are **appended to PATH**, so the system PATH and any PATH set in your shell profile are preserved. Command-line tools are resolved by the shell itself. `.app` bundles are matched case-insensitively and launched via `open -b <bundleId>`.

Custom paths live in:
`~/Library/Application Support/RunProcess/paths.yml`

Format:

```yml
paths:
  - /Applications
  - ~/bin
  - /opt/homebrew/bin
```

Changes take effect immediately. *(Note: Custom PATH injection requires `zsh`).*

---

## Shell

In **Settings → General → Shell**, you can select the shell used for executing commands. RunProcess supports custom shells (e.g., `bash`, `fish`), but features like **Session Mode** and **Custom PATH injection** require `zsh`.

---

## Sudo

Enable "Run as root" before executing a command to receive a password prompt.

Every sudo command requires entering the password again. The password is used only in memory during execution and is never stored or logged.

### Default Sudo

In **Settings → Sudo**, enable **Always run as root** to lock the main window's sudo toggle to the on position. The toggle becomes read-only, marked with a solid lock icon. Every command still prompts for the password.

---

## Remote Execution

RunProcess can drive another Mac that has **Settings → Remote → Allow Remote Control** enabled.

- **Host (controlled Mac)** — decides everything that matters: capabilities (commands, workflows, root, aliases, history, files), blocked words, maximum timeout, paired clients, and the remote audit log. Remote commands run with the host's own shell, working directory and custom PATH; root commands still require the host's *Run as root* permission.
- **Client (controlling Mac)** — pair once with **Settings → Remote → Add Host** (address, ports, 6-digit code), then pick the host from the menu bar's Remote submenu. The paired token is stored in the Keychain; the pairing response is encrypted and session authentication uses a challenge-response proof, so the token never travels in clear text.
- **Execution** — the client keeps one encrypted connection per host with a heartbeat, streams output while a command runs, and supports cancel and a configurable timeout. A timeout or cancel kills the whole remote process group instead of leaving orphan processes.
- **Re-pair after upgrading** — protocol v2 is not compatible with the old v1 handshake. Update both Macs, then pair the host again.

For the wire-level details, see [Remote Protocol v2](Docs/en/Remote-Protocol.md).

---

## App Intents (Shortcuts)

RunProcess integrates with macOS Shortcuts and Siri. You can use actions like:

- **Run Command** — Execute a command in the background and return the output.
- **Search Command History** — Find previously executed commands.
- **Add Alias** — Create a new alias programmatically.
- **Clear Command History** — Wipe the history.

---

## Updates

RunProcess uses [Sparkle](https://sparkle-project.org) to deliver updates.

- **Check for Updates** — Available in the menu bar (`⌘U`)
- **Automatic checks** — Toggle in Settings → Updates. Checks once a day in the background
- **Automatic downloads** — Toggle in Settings → Updates. Installation still requires confirmation

Update packages are cryptographically signed and verified before installation.

---

## Help

Press `⌘/` or choose **RunProcess Help** from the menu bar. The help window has a sidebar of topics covering Overview, Keyboard Shortcuts, Command Tips, Session Mode, Running as Root, Aliases, Appearance, and Remote Execution.

---

## Language

RunProcess supports English, Simplified Chinese, and Traditional Chinese. To use a different language for RunProcess only, go to **System Settings → General → Language & Region → Applications** and select RunProcess. This feature requires macOS 13 or later.

---

## Requirements

- macOS 13.0 or later
- Apple Silicon or Intel

---

## Installation

### Download (Recommended)

Choose the version you want to install:

- **Stable Release**: [Download RunProcess.zip](https://downloads.caohaoran.dpdns.org/downloads/runprocess/RunProcess.zip)
- **Preview**: [Download RunProcess-Preview.zip](https://downloads.caohaoran.dpdns.org/downloads/runprocess/RunProcess-Preview.zip)

You can also browse older versions on [GitHub Releases](https://github.com/CaoHaoran-Dev/RunProcess/releases).

1. Download and unzip the file.
2. Move `RunProcess.app` to your `Applications` folder.

> **Note:** The application is not notarized, so macOS may display a security warning on first launch (go to **System Settings → Privacy & Security** and click **Open Anyway**). The Preview version stores user data in `~/Library/Application Support/RunProcess-Beta/`.

### Preview Build

A Preview build ships alongside the stable release and carries the same feature set; upcoming changes land there first. It uses a separate data directory (`RunProcess-Beta`) and update feed, so it can be installed next to the stable release.

- **Download**: [RunProcess-Preview.zip](https://downloads.caohaoran.dpdns.org/downloads/runprocess/RunProcess-Preview.zip)
- **Details**: [About Preview Version](Docs/en/About-Preview-Version.md)

### Nightly Build

Preview builds are also packaged by the [Night Build workflow](https://github.com/CaoHaoran-Dev/RunProcess/actions/workflows/nightly.yml) — scheduled for 22:00 Beijing time and runnable on demand. Each run uploads `RunProcess-Preview.YYYY.MM.DD.zip` (date in Beijing time) to its **Artifacts**; GitHub sign-in is required to download.

### Homebrew

```bash
brew tap CaoHaoran-Dev/apptap
brew trust CaoHaoran-Dev/apptap
brew install runprocess
```

### Build from Source

```bash
git clone https://github.com/CaoHaoran-Dev/RunProcess.git
cd RunProcess
xcodebuild -project RunProcess.xcodeproj \
  -scheme RunProcess \
  -configuration Release \
  -destination "platform=macOS" \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  build
```

The built app is at `build/Build/Products/Release/RunProcess.app`. To build the Preview version, replace `-scheme RunProcess` with `-scheme "RunProcess Preview"`. Requires Xcode 16.0 or later.

### Try It Online

Visit the GitHub Pages demo:
[Process WebHub](https://CaoHaoran-Dev.github.io/Process-WebHub/runprocess)

---

## Configuration Files

RunProcess stores user data in:
`~/Library/Application Support/RunProcess/`

*(For the Beta/Preview version, the folder is `RunProcess-Beta`)*

```
├── aliases.yml         # command aliases
├── history.yml         # command history (max 500 entries)
├── paths.yml           # custom executable search paths
├── workflows.yml       # multi-line workflows
├── remote_hosts.yml    # remote hosts this Mac can control
├── paired_clients.yml  # devices allowed to control this Mac
├── remote_access.yml   # remote capabilities, blocked words, host max timeout
└── remote_audit.jsonl  # remote execution audit log
```

### Migration

Older JSON files (`aliases.json`, `history.json`) are migrated automatically on first launch.

---

## Tech Stack

Swift and SwiftUI

---

## Contributing

Contributions are welcome! Please read the [Contributing Guide](CONTRIBUTING.md) for development setup, code style, and pull request guidelines.

- **Security Issues**: Do not open a public issue. Please report vulnerabilities privately via [GitHub Security Advisories](https://github.com/CaoHaoran-Dev/RunProcess/security/advisories/new). See [SECURITY.md](SECURITY.md) for details.

This project is licensed under the [MIT License](LICENSE.md).

MIT © 2026 [CaoHaoran-Dev](https://github.com/CaoHaoran-Dev)
