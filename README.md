<div align="center">

<img src="Images/AppIcon.png" width="112" alt="RunProcess app icon">

<h1>RunProcess</h1>

<p><strong>A Spotlight-style command launcher for macOS.</strong><br>
One hotkey away, with a real shell and readable output.</p>

<p>
  <a href="#requirements"><img src="https://img.shields.io/badge/macOS-13.0%2B-1c1c1e?style=flat-square&logo=apple&logoColor=white" alt="macOS 13+"></a>
  <a href="#tech-stack"><img src="https://img.shields.io/badge/SwiftUI-native-F05138?style=flat-square&logo=swift&logoColor=white" alt="SwiftUI"></a>
  <a href="Docs/en/Releases-Notes/Stable/Release-Notes-3.7.1.md"><img src="https://img.shields.io/badge/release-3.7.1-0A84FF?style=flat-square" alt="Release 3.7.1"></a>
  <a href="LICENSE.md"><img src="https://img.shields.io/badge/license-MIT-2EA44F?style=flat-square" alt="MIT License"></a>
</p>

<p>
  <a href="#installation"><strong>Download</strong></a> ·
  <a href="#features">Features</a> ·
  <a href="#keyboard-shortcuts">Keyboard shortcuts</a> ·
  <a href="#remote-macs">Remote Macs</a> ·
  <a href="#build-from-source">Build from source</a>
</p>

<p>English · <a href="Docs/zh-Hans/README.zh-Hans.md">简体中文</a> · <a href="Docs/zh-Hant/README.zh-Hant.md">繁體中文</a></p>

</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Images/RunProcessDemo-Dark.png">
    <img src="Images/RunProcessDemo-Light.png" alt="RunProcess running fastfetch" width="100%">
  </picture>
</p>

RunProcess is a lightweight macOS command launcher in the spirit of the Windows Run dialog, rebuilt around a real shell. Summon it with a hotkey, type a command, and read the result — with ANSI colors, tab completion, history, aliases, sudo, and remote Macs.

> [!NOTE]
> **New in 3.7.1** — A theme preset gallery and `.rtp` theme packages, a Development & Debug window, SF Symbol output notices, a Lite-mode terminal, and window-close and theme fixes. [Read the release notes →](Docs/en/Releases-Notes/Stable/Release-Notes-3.7.1.md)

## Installation

### Download

| Channel | What it is | Get it |
| :--- | :--- | :--- |
| **Stable** | The current release (3.7.1) | [RunProcess.zip](https://downloads.caohaoran.dpdns.org/downloads/runprocess/RunProcess.zip) |
| **Preview** | Beta channel with its own data directory and update feed; builds may be unstable | [RunProcess-Preview.zip](https://downloads.caohaoran.dpdns.org/downloads/runprocess/RunProcess-Preview.zip) |

1. Download and unzip the archive.
2. Move `RunProcess.app` to `/Applications`.
3. Launch the app, then press `⌘⌥R`.

> [!WARNING]
> RunProcess is not notarized by Apple. If macOS blocks the first launch, open **System Settings → Privacy & Security** and click **Open Anyway**.

The Preview build stores data in `~/Library/Application Support/RunProcess-Beta/` and uses its own update feed, so it can sit next to the stable release. [About the Preview version →](Docs/en/About-Preview-Version.md)

### Homebrew

```bash
brew tap CaoHaoran-Dev/apptap
brew trust CaoHaoran-Dev/apptap
brew install runprocess
```

> The cask in this tap can lag behind the download above. Run `brew info runprocess` to see which version it will install.

### Requirements

- macOS 13.0 or later
- Apple Silicon or Intel

## Features

| Area | What you get |
| :--- | :--- |
| **Run anything** | Any shell command with live output, full ANSI (8/16/256 colors and 24-bit truecolor), tab completion, multi-line input, drag-and-drop file paths, YAML workflows, and a built-in PTY terminal for programs such as vim, nano, htop and less. |
| **Find it again** | Frecency-ranked history (`↑` / `↓`), fuzzy search with `⌘H`, aliases (optionally kept unexpanded on execute), command suggestions, and custom executable paths. |
| **Feel native** | Classic or Lite window, None / Frosted Glass / Liquid Glass, a theme preset gallery with `.rtp` packages, a compact Spotlight-style panel, multiple windows (each an independent session), hide on deactivate, and in-app Help. |
| **Stay in control** | Sudo passwords are used only in memory; optional always-root mode, persistent session shell, custom shell and working directory, and readable error explanations. |
| **Go remote** | Pair another Mac, keep one encrypted streaming connection per host, run remote commands in a host PTY with synchronized input and resize, let the host own shell/PATH/timeout, and enforce per-capability permissions, blocked words, and an audit log. |
| **Make it yours** | App Intents for Shortcuts and Siri; a custom `❯_` menu bar icon; eight interface languages; and a Development & Debug window for execution limits, logs, and theme tools. |

## Usage

Click the `❯_` icon in the menu bar (or press `⌘⌥R`), type a command, and press `Enter`.

| Try this | What happens |
| :--- | :--- |
| `ls ~/Downloads` | List files |
| `open .` | Open the current directory in Finder |
| `git status` | Show Git status, with colors |
| `/System/Applications/Calculator.app` | Opens Calculator; the `open` prefix is added for you |

> [!TIP]
> Drag a file from Finder to insert its escaped path. `Tab` opens the completion popup, `↑` / `↓` walk history, and `⇧Enter` adds a new line.

## Keyboard shortcuts

| Action | Key | Action | Key |
| :--- | :--- | :--- | :--- |
| Show / hide window | `⌘⌥R` | Execute | `Enter` |
| New window | `⌘N` | New line | `⇧Enter` |
| Hide window | `⌘W` | Completion | `Tab` |
| Open Settings | `⌘,` | History | `↑` / `↓` |
| Open Help | `⌘/` | History search | `⌘H` |
| Force PTY / terminal input | `⌘I` | | |
| Check for updates | `⌘U` | Re-run last command | `⌘R` |
| Quit | `⌘Q` | | |

`⌘⌥R` is configurable in **Settings → General**.

## Interface

### Interface modes

In **Settings → Appearance → Interface Mode**:

| Mode | Looks like | Best for |
| :--- | :--- | :--- |
| **Classic** | The standard window with input, sudo toggle, and output area | Long output and detailed inspection |
| **Lite** | A minimal, Spotlight-style single line that expands only when there is output | Quick one-liners |

Changes take effect in newly opened windows.

### Appearance and personalization

**Settings → Appearance** is organized into Interface, Theme, Window, Text, Terminal Colors, and Layout.

| Setting | What it does |
| :--- | :--- |
| Window material | Solid, Frosted Glass (`NSVisualEffectView`), or Liquid Glass (macOS 26+) |
| Accent color | Follow the system accent or pick a preset / custom color |
| Background image | Optional image with adjustable opacity |
| Text | Font family, size, and color for input, output, and terminal separately |
| Terminal colors | ANSI 16-color palettes for light and dark, plus an editor |
| Layout | Relaxed, Standard, Compact, or a custom content padding |
| Theme presets | Thumbnail gallery; save, rename, delete, import, export, reload, and reset themes |

The theme is stored in `~/Library/Application Support/RunProcess/Preferences/theme.yml`; Beta and Debug builds use their own folders. User-saved and imported presets live as folders under `Preferences/Themes/`, each containing its YAML, background image, and optional `info.yml` metadata. The active theme references a preset’s `Backgrounds/` image directly instead of keeping a copy; only an unsaved theme’s own background lives in `Preferences/Current/Backgrounds/`. The page shows the current theme preview and name at the top, with thumbnails of the other presets below; thumbnails render the real window over the default wallpaper for your macOS version and light or dark appearance. Click a thumbnail to apply it. Use **More** next to the current theme preview to save the current appearance as a named theme, import a `.rtp` package or YAML theme, or export the theme as a `.rtp` (RunProcess Theme Package) archive. Export has advanced options for including an `info.yml` with the author, version, description, homepage, and license. Right-click a theme to view or edit its properties, export it, or rename and delete saved themes; the built-in default theme cannot be renamed or deleted. **Reset Theme…** at the bottom of the page restores only the theme. The default is Frosted Glass on macOS 15 and earlier, and Liquid Glass on macOS 26 and later; the Liquid Glass option is hidden on systems that do not support it. Appearance applies to the main window, the suggestion panel, and the About window; Settings and Help keep the standard system appearance.

### Window behavior

RunProcess is a menu bar accessory: the Dock icon is hidden, and the main window is a compact Spotlight-style panel that expands as output appears. By default, all windows hide automatically when the app loses focus, matching Spotlight. Disable this in **Settings → General**.

### Help

Press `⌘/` or choose **RunProcess Help** from the menu bar. The help window has a sidebar covering Overview, Keyboard Shortcuts, Command Tips, Session Mode, PTY Mode, Running as Root, Aliases, Appearance, and Remote Execution. The Appearance topic walks through theme presets, window materials, text settings, terminal colors, and layout density.

## Development & Debug

Hold **Option** while opening **Settings** from the menu bar. The menu item changes to **Development & Debug…**; click it to open the window.

| Section | What it does |
| :--- | :--- |
| **Overview** | Build and runtime details; copy a diagnostic report; show the data folder in Finder. |
| **Execution** | Adjust the local command timeout (5–300 seconds) and maximum output (1–50 MB), or reset these limits to defaults. The output limit applies to local commands, PTY output, and persistent shell sessions; interactive PTY sessions and remote commands are not affected by the timeout. |
| **Advanced** | Set the initial PTY columns and rows, WebSocket and pairing ports, heartbeat interval and timeout, and remote output and file-transfer limits. Also opens raw preferences (JSON) and data-file (YAML) editors; saving requires macOS authorization. Port changes take effect after the remote server restarts. |
| **Debug Tools** | Reload the theme from disk, check and restart the remote server, enable, clear or reveal the remote debug log, and enable stage tracing for command preprocessing, suggestions, output rendering, or error explanations. Traces record per-stage metadata only, never command text, paths, or output. |
| **Storage & Logs** | Shows where the app stores data, themes, and logs, with **Show in Finder** for each location. |
| **Danger Zone** | Clear command history, aliases, workflows, custom paths, the current theme, remote hosts, or paired clients, and reset all settings. Each action requires macOS authorization with your password. |

Some changes take effect after restarting the app. The raw editors and destructive actions are protected by the system authorization prompt.

## Shell & execution

### Shell

Choose the shell in **Settings → General → Shell**. RunProcess supports custom shells such as `bash` and `fish`, but **Session Mode** and **Custom PATH injection** require `zsh`.

### Session mode

Enable it in **Settings → Session**. This only affects newly opened windows.

In session mode, each window keeps a long-running shell process (requires `zsh`). `cd` and `export` persist across commands in the same window, closer to a real terminal.

The window title displays `RunProcess - Session — <current directory>`.

| Behavior | Non-session | Session |
| :--- | :--- | :--- |
| After `cd` | Still in the default working directory | Switched to the new directory |
| After `export` | Environment variable is lost | Environment variable is retained |
| Startup overhead | A new shell per command | One shell, reused |
| Isolation | Fully isolated | Shared state within the session |

### PTY mode

Enable **Settings → Session → PTY Mode** to run commands in a pseudo-terminal (PTY), so interactive programs that need a real TTY — vim, nano, htop, less and other TUIs — work inside RunProcess. Session Mode windows and background or Shortcut execution use the PTY path too.

PTY output appears in a built-in terminal view with keyboard and IME input, paste, and window resizing. Commands that are not recognized as interactive switch to the terminal automatically when they start using terminal control sequences. Press `⌘I` to force the current command into PTY mode; while a terminal is active it switches focus between the terminal and the command field.

In Lite interface mode, the interactive terminal opens in a compact glass card: the input row sits on top, followed by a hint bar and the terminal content.

Remote commands can use the host's PTY as well. Turn on PTY Mode or press `⌘I`, and the terminal size, keyboard input, and resizing are synchronized over the encrypted connection.

### Sudo

Enable **Run as root** before executing a command to receive a password prompt.

Every sudo command asks for the password again. The password is used only in memory during execution and is never stored or logged.

In **Settings → Sudo**, **Always run as root** locks the main window's sudo toggle to the on position. The toggle becomes read-only, marked with a solid lock icon. Every command still prompts for the password.

### Paths

**Settings → Paths** has two sections.

**Default Working Directory** sets the working directory for new windows. If unset, the home directory is used. If the configured path no longer exists, RunProcess falls back to the home directory and shows a warning in Settings.

**Custom Paths** adds folders whose command-line tools and `.app` bundles can be run by name.

| Input | Runs |
| :--- | :--- |
| `myscript` (in `~/bin`, which is added here) | `~/bin/myscript` |
| `fastfetch` (installed via Homebrew) | `/opt/homebrew/bin/fastfetch` |
| `Safari` (`/Applications` added here) | `/Applications/Safari.app` |

Folders here are **appended to PATH**, so the system PATH and any PATH from your shell profile are preserved. Command-line tools are resolved by the shell itself. `.app` bundles are matched case-insensitively and launched with `open`.

Custom paths live in `~/Library/Application Support/RunProcess/paths.yml`:

```yml
paths:
  - /Applications
  - ~/bin
  - /opt/homebrew/bin
```

Changes take effect immediately. Custom PATH injection requires `zsh`.

### Aliases

Aliases define short names for frequently used commands. In completion they rank above history and command suggestions; workflows rank highest.

| Alias | Expands to |
| :--- | :--- |
| `gs` | `git status` |
| `gp` | `git pull --rebase` |
| `ll` | `ls -lah` |
| `serve` | `python3 -m http.server 8000` |

Custom aliases live in `~/Library/Application Support/RunProcess/aliases.yml`:

```yml
aliases:
  - name: gs
    expansion: git status
  - name: serve
    expansion: python3 -m http.server 8000
    keepAliasOnExecute: true
```

Aliases run their expansion by default. Set `keepAliasOnExecute: true` (or enable **Keep alias unexpanded** in the alias editor) to keep the alias name in the input field and history while still running the expanded command.

Restart the app after editing the file by hand; changes made in **Settings → Aliases** apply immediately.

### Command history

Every command you run in a window is recorded. History powers two features:

- **`↑` / `↓` navigation** — ranked by frecency: frequently and recently used commands rise to the top
- **`⌘H` search** — fuzzy matching across the whole history (`gst` matches `git status`)

History lives at `~/Library/Application Support/RunProcess/history.yml` (the Preview build uses `RunProcess-Beta`). It keeps up to 500 entries and prunes the oldest least-recently-used ones first. Clear it from the menu bar with **Clear Command History**.

### Workflows

Save multi-line scripts as workflows in **Settings → Workflows**, then type the workflow name in the input field to run it. They live in `~/Library/Application Support/RunProcess/workflows.yml`:

```yml
workflows:
  - name: deploy
    description: Deploy to production
    commands: |
      git pull
      npm run build
```

## Remote Macs

RunProcess can drive another Mac with **Settings → Remote → Allow Remote Control** enabled.

| Role | Responsibility |
| :--- | :--- |
| **Host** | Owns capabilities (commands, workflows, root, aliases, history, files), blocked words, maximum timeout, paired clients, and the audit log. Commands run with the host's shell, working directory, and PATH; root commands still need the host's *Run as root* permission. |
| **Client** | Pairs once with **Settings → Remote → Add Host**, then picks the host from the menu bar. The pairing exchange is encrypted and authenticated with a challenge-response proof; the token is stored in the Keychain. |
| **Link** | One persistent encrypted connection per host, with heartbeat, streamed output, cancel, and timeout. Cancel or timeout terminates the remote process group. |

Pairing takes three steps:

1. On the host, enable **Allow Remote Control** and grant the capabilities you want.
2. On the client, choose **Settings → Remote → Add Host** and enter the address, ports, and the 6-digit code.
3. Pick the host from the menu bar's Remote submenu.

> [!IMPORTANT]
> 3.7.1 uses protocol v2. For remote PTY, update both Macs; existing v2 pairings continue to work. Older hosts ignore the PTY request and run through the pipe-based path. v1 pairings are rejected rather than downgraded.

For the wire-level details, see [Remote Protocol v2](Docs/en/Remote-Protocol.md).

## App Intents

RunProcess integrates with macOS Shortcuts and Siri:

- **Run Command** — execute a command in the background and return the output
- **Search Command History** — find previously executed commands
- **Add Alias** — create a new alias programmatically
- **Clear Command History** — wipe the history
- **Run Remote Command** — execute a command on a paired Mac
- **Search Remote History** — search a paired Mac's command history

## Updates

RunProcess uses [Sparkle](https://sparkle-project.org) to deliver updates.

- **Check for Updates** — menu bar, or `⌘U`
- **Automatic checks** — once a day, toggled in **Settings → Updates**
- **Automatic downloads** — toggled in **Settings → Updates**; installation still requires confirmation

Update packages are cryptographically signed and verified before installation.

## Data files

RunProcess stores user data in `~/Library/Application Support/RunProcess/` (the Preview build uses `RunProcess-Beta`, and Debug builds use `RunProcess-Debug`):

```
├── aliases.yml         # command aliases
├── history.yml         # command history (max 500 entries)
├── paths.yml           # custom executable search paths
├── workflows.yml       # multi-line workflows
├── remote_hosts.yml    # remote hosts this Mac can control
├── paired_clients.yml  # devices allowed to control this Mac
├── remote_access.yml   # remote capabilities and blocked words
└── remote_audit.jsonl  # remote execution audit log
```

Older JSON files (`aliases.json`, `history.json`) are migrated automatically on first launch.

## More ways to run it

### Nightly build

Preview builds are packaged by the [Night Build workflow](https://github.com/CaoHaoran-Dev/RunProcess/actions/workflows/nightly.yml), scheduled for 22:00 Beijing time and runnable on demand. Each run uploads `RunProcess-Preview.YYYY.MM.DD.zip` (date in Beijing time) to its **Artifacts**; GitHub sign-in is required to download.

### Try it online

Visit the GitHub Pages demo: [Process WebHub](https://CaoHaoran-Dev.github.io/Process-WebHub/runprocess).

## Language

RunProcess supports English, Simplified Chinese, Traditional Chinese, Japanese, Korean, French, German, and Spanish. To use a different language for RunProcess only, go to **System Settings → General → Language & Region → Applications** and select RunProcess. Requires macOS 13 or later.

## Build from source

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

The built app is at `build/Build/Products/Release/RunProcess.app`. Replace `-scheme RunProcess` with `-scheme "RunProcess Preview"` to build the Preview app, which lands at `build/Build/Products/Release/RunProcess Preview.app`. Requires Xcode 16.0 or later.

## Tech stack

| Layer | Built with |
| :--- | :--- |
| Language & UI | Swift, SwiftUI |
| Updates | [Sparkle](https://sparkle-project.org) |
| Global shortcuts | [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) |
| Remote link | RemoteLinkKit (Swift package) |
| Configuration | YAML via [Yams](https://github.com/jpsim/Yams) |

## Contributing

Contributions are welcome! Read the [Contributing Guide](CONTRIBUTING.md) for development setup, code style, and pull request guidelines.

Security issues: do not open a public issue. Report vulnerabilities privately through [GitHub Security Advisories](https://github.com/CaoHaoran-Dev/RunProcess/security/advisories/new). See [SECURITY.md](SECURITY.md) for details.

RunProcess is released under the [MIT License](LICENSE.md).

<div align="center">
  <sub>MIT © 2026 <a href="https://github.com/CaoHaoran-Dev">CaoHaoran-Dev</a></sub>
</div>
