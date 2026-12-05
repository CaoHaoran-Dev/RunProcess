# RunProcess 3.6.2

> English · [简体中文](../../../zh-Hans/Releases-Notes/Stable/Release-Notes-3.6.2.zh-Hans.md) · [繁體中文](../../../zh-Hant/Releases-Notes/Stable/Release-Notes-3.6.2.zh-Hant.md)

## Added

- **Local Network Access** - The app now declares its Bonjour service (`_runprocess._tcp`) and a local-network usage description, so discovering nearby Macs works on macOS 15 and later, where the system asks for permission once.

## Changed

- **Native Settings and Help** - Both windows now use standard macOS chrome: a full-height sidebar with the traffic lights over it, the system sidebar list, grouped forms, and the system search field in Help. They follow the system appearance; the custom glass title bar and scroller styling are gone.
- **Remote Rescan** - The remote submenu always offers "Search Again", so you no longer have to wait for the discovery timeout.
- **Notification Permission** - The app asks for notification permission at launch again, so a pairing code can arrive as a system notification without enabling remote control first. This reverses the "Notification Permission Timing" change in 3.6.0.
- **Same Version on Both Macs** - The remote wire protocol is not stable across releases; update both ends together.

## Fixed

- **Pairing Then Timeout** - A Mac could pair successfully but its first command timed out, because the paired client was recorded asynchronously. The record is now stored before the token is returned.
- **Self Discovery** - The local Mac no longer appears in the "nearby devices" list.
- **Remote Connections** - Bonjour advertising used a second listener on port 52731 with no connection handler; it now runs on the WebSocket listener, so incoming connections are no longer lost.
- **Update Feed** - The Sparkle feed URL is supplied through the updater delegate instead of the deprecated `SUFeedURL` user default, and stale values from earlier builds are cleared.

## Migration

From 3.6.0: nothing to migrate. Existing data files continue to work; `workflows.yml`, `remote_hosts.yml`, `paired_clients.yml` and `remote_access.yml` are created on first use.

On macOS 15 and later, the first nearby-Mac discovery asks for local network access. Notifications are requested at launch.

From the Preview build: the two builds keep separate data directories (`RunProcess` and `RunProcess-Beta`), so aliases, history, workflows and paired hosts are not carried over. Re-pair remote hosts after switching.

Remote control is off by default. If you turn it on, grant capabilities explicitly.

## Note

The app is not notarized by Apple. On first launch, right-click the app, select Open, and confirm.

Update packages are EdDSA-signed and verified before installation. Passwords and signing keys are never stored or transmitted.

Requires macOS 13.0 or later.
