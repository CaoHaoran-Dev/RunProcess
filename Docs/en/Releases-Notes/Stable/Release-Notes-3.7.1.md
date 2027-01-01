# RunProcess 3.7.1

> English · [简体中文](../../../zh-Hans/Releases-Notes/Stable/Release-Notes-3.7.1.zh-Hans.md) · [繁體中文](../../../zh-Hant/Releases-Notes/Stable/Release-Notes-3.7.1.zh-Hant.md)

## Added

- **Theme Preset Gallery** - Settings > Appearance now shows the current theme as a preview alongside a gallery of preset thumbnails. Click a thumbnail to apply it. Save the current appearance as a named theme, rename or delete saved themes, and confirm before replacing an existing name; the built-in default theme cannot be renamed or deleted. Thumbnails render the real window over the default wallpaper for your macOS version and light or dark appearance.
- **Theme Packages (.rtp)** - Export the current theme or any saved preset as a `.rtp` package containing `theme.yml`, the background image and an optional `info.yml`. Export can include the author, version, description, homepage and license. Import `.rtp` packages or YAML themes; the imported theme is added to your presets and applied. Right-click a theme to view or edit its properties.
- **Development & Debug Window** - Hold Option while opening **Settings** from the menu bar to open **Development & Debug…**. The menu item changes while Option is held. The window includes:
  - **Overview** - Build and runtime details, **Copy Diagnostic Report**, and **Show Data Folder in Finder**.
  - **Execution** - Adjust the local command timeout (5–300 seconds) and maximum output (1–50 MB), or reset these limits to defaults. The output limit applies to local commands, PTY output and persistent shell sessions; interactive PTY sessions and remote commands are not affected by the timeout.
  - **Advanced** - Set initial PTY columns and rows, WebSocket and pairing ports, remote heartbeat interval and timeout, and remote output and file-transfer limits. Also opens raw preferences (JSON) and data-file (YAML) editors; saving requires macOS authorization. Port changes take effect after restarting the remote server.
  - **Debug Tools** - Reload the theme from disk, check and restart the remote server, enable, reveal or clear the remote debug log, and enable stage tracing for command preprocessing, suggestions, output rendering or error explanations. Traces record per-stage metadata only, never command text, paths or output content.
  - **Storage & Logs** - Shows where the app stores data, themes and logs, with **Show in Finder** for each location.
  - **Danger Zone** - Clear command history, aliases, workflows, custom paths, the current theme, remote hosts or paired clients, and reset all settings. Every action requires macOS authorization with your password.

## Changed

- **Output Notices** - Execution results, error explanations and truncation warnings now use SF Symbol icons for success, failure, cancellation and warnings instead of emoji.
- **Lite Terminal** - In Lite interface mode, interactive PTY sessions open in a compact glass card with the input row on top, a terminal hint bar and the terminal below.
- **Localized Messages** - Timeout, exit code, executor, PTY-open and output-truncation messages now appear in the interface language across all eight languages.

## Fixed

- **Closing a Window Cancels Its Command** - Closing a window now cancels the command running in it, including local, PTY and remote execution, so it does not continue in the background. Late output from a cancelled or earlier command no longer replaces the **Cancelled** notice or a newer command's output.
- **Theme Backgrounds** - Saving or importing a theme no longer keeps duplicate background images. Unused copies are cleaned up, and deleting a saved theme keeps the current appearance intact.
- **Settings Navigation** - Removed the duplicate disclosure chevron in Settings sidebar rows.

## Migration

From 3.7.0: existing aliases, history, workflows, custom paths, paired hosts and saved themes remain. Background images from the previous layout are moved automatically into the matching theme folder or `Preferences/Current/Backgrounds/`. The remote protocol is still v2, so existing pairings continue to work without re-pairing.

From the Preview build: the two builds use separate data directories (`RunProcess` and `RunProcess-Beta`), so aliases, history, workflows and paired hosts are not carried over. Re-pair remote hosts after switching.

Remote control is off by default. If you turn it on, grant capabilities explicitly.

## Note

The app is not notarized by Apple. On first launch, right-click the app, select Open, and confirm.

Update packages are EdDSA-signed and verified before installation. Passwords and signing keys are never stored or transmitted.

Requires macOS 13.0 or later.
