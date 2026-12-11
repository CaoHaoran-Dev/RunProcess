# RunProcess 3.6.3

> English · [简体中文](../../../zh-Hans/Releases-Notes/Stable/Release-Notes-3.6.3.zh-Hans.md) · [繁體中文](../../../zh-Hant/Releases-Notes/Stable/Release-Notes-3.6.3.zh-Hant.md)

Protocol reference: [Remote Protocol v2](../../Remote-Protocol.md)

## Added

- **Remote Execution 2.0** - Remote connections are now persistent and encrypted end to end, stream output while a command runs, and support cancel and timeout without leaving orphan processes on the host.
- **Host-owned Execution Settings** - Remote commands use the controlled Mac's own shell, working directory and custom PATH. The host also sets a maximum timeout that caps every remote request.
- **Remote Audit Log** - The host records who ran what, from which IP, with exit code, duration and truncation state. Review and clear it in Settings > Remote.
- **Host Management** - Test a host's latency, pair it again, set a custom pairing port, and see each paired client's last-seen time and IP. Paired clients can be disconnected or revoked immediately.
- **Read History Permission** - Reading remote history is now a separate capability from clearing it.
- **More Languages** - The interface is now localized into Japanese, Korean, French, German, and Spanish, in addition to English, Simplified Chinese, and Traditional Chinese.

## Changed

- **Remote Workflows and Aliases** - They are resolved on the host with the host's own `workflows.yml` and `aliases.yml`, instead of being expanded on the controlling Mac.
- **Remote History** - Remote commands are recorded in the host's history, and remote history search returns structured data instead of a text table.
- **Root Execution** - The controlling Mac composes the root command and sends it to the host; the host still enforces the Run as root permission and validates the decoded command before execution.
- **Pairing and Authentication** - The pairing token is encrypted in transit, session authentication uses a challenge-response proof, pairing sessions are one-time and rate-limited, and the token is keyed by a stable host identity so an IP change no longer breaks pairing.
- **Disconnect on Revoke** - Turning off Allow Remote Control, revoking a client, or losing the connection now disconnects channels and kills their running commands immediately.
- **Remote App Intents** - Remote intents no longer consult the controlling Mac's local permission policy, and remote aliases/workflows are resolved on the host.
- **New App Icon and Menu Bar Icon** - The app has a new icon, and the menu bar now uses a custom SF-style `❯_` terminal-prompt glyph. The menu bar icon is a template image, so it adapts to light and dark menu bars.

## Fixed

- **Long Remote Commands** - Remote commands no longer fail at a fixed 10-second deadline; the default is 10 minutes, capped by the host.
- **Cancel and Timeout** - Cancelling or timing out a remote command now terminates its whole process group.
- **History Search with Spaces** - Remote history queries containing spaces are no longer truncated.
- **Pairing Code Fallback** - If notifications are denied, the pairing code is still shown in an alert.
- **Remote File Write** - Remote file writes now send the content in the correct field.
- **First Command After Pairing** - The authenticated connection is reused for the encrypted channel, removing a race where the first command could be lost.

## Migration

From 3.6.2: the wire protocol is now v2. Update both Macs, then **pair the remote hosts again**; old v1 pairings are rejected rather than downgraded. Existing aliases, workflows, history and host entries remain. `remote_access.yml` gains the new `readHistory` capability, and `remote_audit.jsonl` is created on first use.

From the Preview build: the two builds use separate data directories, so aliases, history, workflows and paired hosts are not carried over. Re-pair after switching.

Remote control is off by default. If you turn it on, grant capabilities explicitly.

## Note

The app is not notarized by Apple. On first launch, right-click the app, select Open, and confirm.

Update packages are EdDSA-signed and verified before installation. Passwords and signing keys are never stored or transmitted.

Requires macOS 13.0 or later.
