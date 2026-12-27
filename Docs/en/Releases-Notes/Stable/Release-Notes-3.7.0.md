# RunProcess 3.7.0

> English · [简体中文](../../../zh-Hans/Releases-Notes/Stable/Release-Notes-3.7.0.zh-Hans.md) · [繁體中文](../../../zh-Hant/Releases-Notes/Stable/Release-Notes-3.7.0.zh-Hant.md)

Protocol reference: [Remote Protocol v2](../../Remote-Protocol.md)

## Added

- **PTY Mode** - Run commands in a pseudo-terminal (PTY) so interactive programs that need a real TTY — vim, nano, htop, less and other TUIs — work inside RunProcess. Enable it in Settings > Session; Session Mode windows and background or Shortcut execution can use it too. Press `⌘I` to force the current command into PTY mode.
- **Built-in Terminal** - Interactive PTY output appears in a terminal view with keyboard and IME input, paste, and window resizing. VT100/xterm emulation covers alternate screens, scroll regions, wide characters, split UTF-8, 256/truecolor and DEC graphics. Commands that are not recognized as interactive switch to the terminal when they start using terminal control sequences.
- **Remote PTY** - Remote commands can run in a PTY on the host too. PTY Mode or `⌘I` sends the request, and keyboard input and window resizing travel back over the existing encrypted channel. Both Macs can act as controller or host.
- **Keep Alias Unexpanded** - An alias can keep its short name in the input field and history when executed instead of showing the expanded command. Turn it on in the alias editor or with `keepAliasOnExecute: true` in `aliases.yml`.
- **Personalization Themes** - A new Appearance page adds Theme presets with window material (Solid, Frosted Glass, Liquid Glass), accent color, an optional background image with adjustable opacity, text settings, terminal colors, and layout density. Input, output and terminal can each use their own monospaced font, size and color. Terminal colors support separate light and dark 16-color ANSI palettes that also drive the PTY terminal. Import or export a theme as YAML, reload it after editing, and reset to defaults; the active theme lives in `~/Library/Application Support/RunProcess/Preferences/theme.yml`.

## Changed

- **Interactive Command Detection** - More REPLs, pagers, TUI tools, and ssh/scp/sftp variants are recognized up front, and terminal control sequences in output trigger the terminal view at runtime.
- **Settings** - Settings uses system-style SF Symbol tiles and sidebar colors; Remote settings now use system-style subpage navigation, and the sidebar can be collapsed for more room. Appearance is grouped into Interface, Theme, Window, Text, Terminal Colors and Layout; detail content now grows with the window instead of a fixed 540 pt cap, and Explain common command errors moved to General → Command Output.
- **Menu Bar** - Status menu items now use icons, while the primary actions stay compact.
- **Help** - Help content was reorganized, with updated topics for PTY Mode, aliases, shortcuts and remote execution; the Appearance topic now covers theme presets, window materials, text, terminal colors and layout.
- **Launch Behavior** - With "Hide window on launch" enabled, the session window is created lazily instead of keeping an invisible window around. A short startup grace period prevents an app launched from Xcode or the background from hiding its window before it is shown.
- **Debug Data Isolation** - Debug builds now use `RunProcess-Debug/`, the `test.` UserDefaults prefix and a separate Keychain service, keeping development data away from stable data.

## Fixed

- **Hidden Window Pages** - When the main window is hidden and another app has focus, Settings, Help, a new window and history now open reliably from the menu bar; the app activates first and brings the window to the front.
- **Dock Icon on Reopen** - Opening the running `.app` again from Finder no longer makes the Dock icon appear; the app stays a menu bar accessory and restores the main window.
- **Remote PTY Alignment** - The host PTY is created with the controller's terminal size, early resize and input messages are buffered until the command exists, and PTY output and completion frames are sent in order. Remote terminal output no longer renders misaligned.
- **CLI Tools in App Bundles** - A command pointing at a CLI executable inside an `.app` bundle is no longer rewritten into an `open` command.
- **Startup Window Visibility** - Startup and wake no longer hide the main window immediately or create an empty window at the lower-left corner.
- **Blank Notification Icon** - Notifications such as pairing codes could keep showing the blank placeholder icon after the app icon changed. When the bundled icon changes, RunProcess now re-registers the app and refreshes the macOS icon and Notification Center caches once.

## Migration

From 3.6.3: existing aliases, history, workflows, custom paths and paired hosts remain. On first launch, the previous window material, output color switch and color scheme are migrated into `~/Library/Application Support/RunProcess/Preferences/theme.yml`; other appearance values use the new defaults. The remote protocol is still v2; `exec-v2` gains optional PTY fields and messages, which older hosts ignore. Update both Macs to use remote PTY.

From the Preview build: the two builds keep separate data directories (`RunProcess` and `RunProcess-Beta`), so aliases, history, workflows and paired hosts are not carried over. Re-pair remote hosts after switching.

Remote control is off by default. If you turn it on, grant capabilities explicitly.

## Note

The app is not notarized by Apple. On first launch, right-click the app, select Open, and confirm.

Update packages are EdDSA-signed and verified before installation. Passwords and signing keys are never stored or transmitted.

Requires macOS 13.0 or later.
