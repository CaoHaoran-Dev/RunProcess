# RunProcess Remote Protocol v2

> English · [简体中文](../zh-Hans/Remote-Protocol.zh-Hans.md) · [繁體中文](../zh-Hant/Remote-Protocol.zh-Hant.md)

Status: **v2**, shipped with RunProcess 3.6.3.

This document describes the application-level protocol between two RunProcess installations:

- **Host** — the Mac that is controlled. It listens, pairs clients, enforces permissions and executes commands.
- **Client** — the Mac that controls a host. It pairs once, keeps an encrypted channel, and sends execution requests.

The protocol is implemented in the app plus the `RemoteLinkKit` package. The app-specific pairing/authentication layer is in `RunProcess/Models/RemotePairingV2.swift`, `RunProcess/Services/RemoteClient.swift` and `RunProcess/Services/RemoteServerManager.swift`.

> This is **not** TLS. `ws://` is plain TCP/WebSocket; confidentiality and integrity come from the application-level AES-256-GCM channel. Assume the local network is trusted for discovery; see [Security boundaries](#12-security-boundaries).

---

## 1. Roles and transports

| Item | Value |
| --- | --- |
| Host WebSocket port | `52731` (default, TCP) |
| Host pairing port | `52732` (default, HTTP/1.1) |
| WebSocket path | `/ws` (client default; the host currently accepts any path) |
| Bonjour service | `_runprocess._tcp` |
| Bonjour TXT | `version=2`, `name=<host name>`, `serverId=<stable UUID>` |
| Pairing scheme | `http://` (not HTTPS) |
| Data channel | WebSocket binary messages |

The host advertises itself with Bonjour. The same listener also accepts WebSocket connections. `RemoteServerManager` filters its own service name out of discovery results.

The **same WebSocket connection** is used for:

1. the plaintext challenge/authentication exchange, and
2. the encrypted command channel.

The connection is not closed and reopened after authentication. This removes a race where the client could miss the challenge or lose its first command.

---

## 2. Pairing (HTTP)

Pairing happens before any WebSocket channel exists. Both endpoints exchange JSON over HTTP/1.1.

### 2.1 `GET /pair/hello`

Request: no body.

Response: `200 application/json` with:

```json
{
  "serverId": "runprocess-<uuid>",
  "nonce": "<64 hex chars>",
  "supportedCiphers": [1],
  "serverName": "Haoran's Mac",
  "authVersion": 2,
  "sessionId": "<uuid>"
}
```

Fields:

| Field | Meaning |
| --- | --- |
| `serverId` | Stable host identity. Persisted in the host's `UserDefaults`. Used in the pairing proof and as the client's Keychain account. |
| `nonce` | 32 random bytes, hex. Fresh per pairing session. |
| `supportedCiphers` | Cipher ids. `1` = AES-256-GCM. |
| `serverName` | Display name. |
| `authVersion` | `2`. A client that sees anything else must refuse to continue. |
| `sessionId` | Identifies this pairing attempt. Must be echoed in `/pair/verify`. |

The host keeps up to 8 concurrent pairing sessions, each valid for 600 seconds. `/pair/hello` is globally rate-limited to one request per second, and pairing-code notifications are throttled.

### 2.2 Pairing code

- 6 decimal digits.
- Valid for 600 seconds.
- 5 failed attempts lock the code for 60 seconds.
- 10 failed attempts invalidate it permanently.
- The code is never sent over the wire. It is used as input to a key derivation and an HMAC proof.

The host shows the code in a system notification. If notifications are denied or cannot be delivered, it shows an in-app alert instead.

### 2.3 Derived keys

All derivations use HKDF-SHA256.

```
pairKey = HKDF(
    IKM  = UTF8(code + serverId),
    salt = nonce,
    info = "pair",
    len  = 32
)

proof = HMAC-SHA256(key = pairKey, data = nonce)

wrapKey = HKDF(
    IKM  = pairKey,
    salt = nonce,
    info = "RunProcess-PairWrap-v2",
    len  = 32
)

token    = 32 random bytes, hex (64 chars)
clientId = SHA256(UTF8(token)) hex
authKey  = HKDF(
    IKM  = UTF8(token),
    salt = "RunProcess-AuthKey-v2",
    info = "RunProcess-AuthKey-v2",
    len  = 32
)
```

- The **client** stores `token` in the Keychain, under the host's stable `serverId`.
- The **host** stores `clientId` in `paired_clients.yml` and `authKey` in the Keychain under `client-auth-<clientId>`.
- `clientId` is only an index. It is not a bearer credential.
- `token` and `authKey` never travel in clear text.

### 2.4 `POST /pair/verify`

Request body:

```json
{
  "proof": "<HMAC hex>",
  "cipherId": 1,
  "deviceName": "Haoran's MacBook",
  "sessionId": "<from hello>"
}
```

`sessionId` is optional for compatibility, but v2 clients must send it. If it is absent, the host uses the most recent pairing session.

The host:

1. finds the pairing session and checks expiry/lock/consumption;
2. recomputes `pairKey` and `proof`;
3. compares in constant time;
4. marks the code consumed and removes the session;
5. generates `token`, `clientId`, `authKey`;
6. saves the client record and the auth key **synchronously** before responding.

Response on success: `200 application/json`

```json
{
  "authVersion": 2,
  "serverId": "runprocess-<uuid>",
  "ciphertext": "<base64>"
}
```

`ciphertext` is AES-256-GCM `combined` (12-byte nonce + ciphertext + 16-byte tag) of:

```json
{ "token": "<64 hex>", "deviceId": "runprocess-<uuid>" }
```

Encryption details:

- key = `wrapKey`
- AAD = `UTF8("RunProcess-PairWrap-v2")`
- The host's response never contains the token in clear text.

HTTP status codes:

| Status | Meaning |
| --- | --- |
| `200` | Success |
| `400` | Malformed request, unknown/expired/consumed session |
| `401` | Proof mismatch |
| `429` | Pairing code locked, or hello rate-limited |
| `404` | Unknown path |
| `500` | Host-side failure |

HTTP pairing limits: 2 MiB total buffered request, 1 MiB body.

---

## 3. WebSocket authentication

### 3.1 Plaintext challenge

After the WebSocket upgrade, the host sends one **plaintext JSON** message (no frame header, no encryption):

```json
{
  "type": "custom",
  "customType": "server-challenge",
  "payload": "<base64 of {serverNonce,cipherId,authVersion,serverId}>"
}
```

Decoded payload:

```json
{
  "serverNonce": "<64 hex>",
  "cipherId": 1,
  "authVersion": 2,
  "serverId": "runprocess-<uuid>"
}
```

The client must install its receive handler **before** connecting, because the challenge can arrive before `connect()` returns.

### 3.2 `client-auth-v2`

The client replies with a plaintext JSON custom message:

```json
{
  "type": "custom",
  "customType": "client-auth-v2",
  "payload": "<base64 of {clientId,clientNonce,proof}>"
}
```

Decoded payload:

```json
{
  "clientId": "<SHA256(token) hex>",
  "clientNonce": "<64 hex>",
  "proof": "<HMAC hex>"
}
```

The proof is:

```
HMAC-SHA256(
  key  = authKey,
  data = UTF8("RunProcess-Auth-v2") || clientNonceBytes || serverNonceBytes
)
```

The host verifies the proof with the stored `authKey`. It does **not** receive the token or its hash as a credential.

On success the host derives:

```
sessionKey = HKDF(
  IKM  = authKey,
  salt = clientNonceBytes || serverNonceBytes,
  info = "RunProcess-Session-v2",
  len  = 32
)
```

and sends a plaintext `auth-ok` custom message. On failure it sends `auth-error` and closes the connection.

The host stores a pending secure session for `clientId`:

- TTL: **300 seconds**
- bound to the client's IP
- one-time: removed as soon as the encrypted channel binds
- capped/cleaned on new authentication attempts

### 3.3 Upgrading the same connection

After `auth-ok`:

1. The client creates the `SecureChannel` with `sessionKey` **on the same transport**.
2. The client installs message handlers, starts the channel, and sends its first encrypted frame: `custom("client-hello")`, sequence `0`.
3. The host decrypts that first frame to identify the pending session, validates that it is `client-hello`, removes the pending session, attaches the `SecureChannel`, and sends `custom("secure-ready")` as its first encrypted message.
4. The client waits for `secure-ready` before sending any command.

The first encrypted frame is consumed for binding and is not delivered to the request dispatcher. This is why it must be a no-op `client-hello`.

If no `secure-ready` arrives within 5 seconds, the client closes the connection.

### 3.4 Heartbeat

- The client sends `ping(timestamp)` every 20 seconds.
- The host replies with `pong(timestamp)`.
- If no `pong` arrives for 60 seconds, the client treats the channel as dead, fails in-flight requests, and reconnects on the next request.

---

## 4. Secure channel and framing

Once bound, every message is an encrypted frame.

### 4.1 Frame layout

```
offset  size  field
0       1     version (1)
1       1     frame type (see below)
2       2     cipherId (big-endian, 1 = AES-256-GCM)
4       4     seq (big-endian)
8       4     payload length (big-endian)
12      N     payload (AES-256-GCM sealed message JSON)
```

- Maximum payload: **16 MiB** (`Frame.maxPayloadSize`).
- `seq` starts at `0` for each channel and increments by one for each frame sent.
- The receiver keeps a replay window of 1024 sequence numbers.

### 4.2 Encryption

- Cipher: AES-256-GCM, 32-byte `sessionKey`.
- Nonce: 12 bytes = 4-byte big-endian `seq` followed by 8 zero bytes.
- AAD: the first **8** header bytes: `version || type || cipherId(2) || seq(4)`. The length field is not authenticated.
- Plaintext: JSON encoding of `ClientMessage` or `ServerMessage`.
- The receiver checks that the decoded message's frame type matches the frame header type.

### 4.3 Frame types

| Value | Type | Direction |
| --- | --- | --- |
| `0x01` | `exec` | client → host |
| `0x02` | `cancel` | client → host |
| `0x03` | `ping` | client → host |
| `0x04` | `pong` | host → client |
| `0x05` | `output` | host → client |
| `0x06` | `done` | host → client |
| `0x07` | `error` | host → client |
| `0x08` | `cwd` | host → client (reserved; currently not emitted) |
| `0x09` | `handshake` | both, used by `custom` |
| `0x0A` | `auth` | both (reserved) |

`custom` messages reuse the `handshake` frame type. The `customType` string inside the payload distinguishes them.

---

## 5. Messages

All messages are JSON. Binary fields are base64 strings unless explicitly stated.

### 5.1 `ClientMessage`

| Type | Fields | Notes |
| --- | --- | --- |
| `exec` | `id`, `cmd`, `timeout` | Legacy path; capability `execCommand`. v2 clients use `exec-v2`. |
| `cancel` | `id` | Cancels the command with this id. |
| `ping` | `timestamp` | Seconds since 1970. |
| `custom` | `customType`, `payload` (base64) | Business messages such as `client-auth-v2`, `client-hello`, `exec-v2`. |

### 5.2 `ServerMessage`

| Type | Fields | Notes |
| --- | --- | --- |
| `output` | `id`, `stream` (`stdout`/`stderr`), `data` (base64) | Streamed while the command runs. |
| `done` | `id`, `exit` (int32), `cwd` | Exit code; `cwd` is currently `"/"`. |
| `error` | `id` (optional), `message` | `id == nil` means a channel-level error. |
| `pong` | `timestamp` | Echo of the ping timestamp. |
| `cwd` | `path` | Reserved/legacy; not emitted. |
| `custom` | `customType`, `payload` (base64) | `server-challenge`, `auth-ok`, `auth-error`, `secure-ready`, `server-shutdown` (reserved). |

---

## 6. `exec-v2`

`exec-v2` is a `custom` message with `customType = "exec-v2"`. Its payload is a JSON object.

### 6.1 Fields

| Field | Type | Required | Meaning |
| --- | --- | --- | --- |
| `id` | string | yes | Command id (UUID). Used for output/cancel/done routing. |
| `cmd` | string | yes | Command to execute. For `sudo`, the client-composed root script. |
| `kind` | string | yes | `command`, `sudo`, `workflow`, `alias`, `history`, `file`. |
| `timeout` | number | yes | Requested timeout in seconds. The host clamps it to its maximum. |
| `validationCommand` | string? | no | Original user command used for policy checks when `cmd` is wrapped. |
| `action` | string? | no | `alias`/`history`/`file` action. |
| `name` | string? | no | Workflow name, alias name, or file path. |
| `value` | string? | no | Alias expansion or file content. |
| `query` | string? | no | History search query. |
| `limit` | number? | no | History result limit. |
| `resolve` | bool? | no | If true, the host resolves its own workflow/alias for `command`. |
| `usePTY` | bool? | no | Run the command in a pseudo-terminal on the host. If omitted, the host's own PTY Mode setting is used. |

### 6.2 `command`

Default kind.

1. If `resolve == true`, the host checks its own `workflows.yml` for a workflow named by the first token.
   - If found: capability `runWorkflow`, validate both the invocation and the workflow body, execute the workflow body.
2. Otherwise, the host expands its own aliases with `AliasStore`.
   - capability `execCommand`
   - validate the original command and the expanded command (including blocked words).
3. Execute with the host's shell, working directory and custom PATH.

The client must not expand its own aliases/workflows for a remote command.

When PTY execution is selected (`usePTY: true`, or omitted while PTY Mode is enabled on the host), the host runs the command through a pseudo-terminal and streams the raw terminal bytes as `output`. A `timeout` of `0` disables the host-side timeout for interactive commands.

### 6.3 `sudo`

Root execution is composed on the **client**, then validated and executed on the host.

Client format (exact prefix/suffix are part of the protocol):

```
/usr/bin/osascript -e 'do shell script "printf %s <base64(command)> | /usr/bin/base64 -D | /bin/zsh -l -s" with administrator privileges'
```

The host:

1. extracts the base64 between the exact prefix and suffix;
2. decodes it as UTF-8;
3. validates the decoded command **and** `validationCommand` against `sudoCommand` and blocked words;
4. executes `cmd` as-is with the host shell.

If the format does not match, the host rejects the request. This prevents a client from hiding a blocked command in the base64 while presenting a clean `validationCommand`.

The local sudo password is never sent.

### 6.4 `workflow`

- `name` identifies a workflow in the host's `workflows.yml`.
- capability `runWorkflow`.
- the host validates the workflow body, then executes its commands.
- arguments are not currently interpolated.

### 6.5 `alias`

- `action = list | add | remove`
- `name` = alias name, `value` = expansion (for `add`)
- capability `modifyAliases`
- replies with text output and `done`.

### 6.6 `history`

- `action = list | search | clear`
- `query` and `limit` are used for `search`/`list`.
- `list`/`search`: capability `readHistory`; reply is a JSON array of:

```json
[
  { "command": "git status", "count": 12, "lastUsed": "2026-12-10T12:34:56Z" }
]
```

- `clear`: capability `modifyHistory`.

### 6.7 `file`

- `action = read | write | list`
- `name` = path
- `value` = content for `write`
- capability `fileAccess`
- `read` is limited to 8 MiB; larger files are rejected.
- `write` is atomic.
- `list` returns sorted entry names, one per line.

### 6.8 Result semantics

- `output` frames stream stdout/stderr while the process runs.
- `done(exit)` closes the request.
- `error(id)` closes the request with a message.
- Server-side output limit: **8 MiB per command**. When exceeded, the host sends a truncation marker and kills the process group.
- Client-side output limit: **8 MiB**. When exceeded, the client cancels the command.

Exit codes:

| Code | Meaning |
| --- | --- |
| process code | Normal command exit |
| `130` | Cancelled by the client |
| `124` | Host-side timeout |

On cancel/timeout the host sends `error(id, message)` rather than `done`; the client maps local cancellation to `RemoteExecError.cancelled` and timeouts to `RemoteExecError.timeout`.

### 6.9 PTY control

When a command runs with `usePTY`, the client sends additional `custom` messages on the same encrypted channel:

| `customType` | Payload (JSON) | Meaning |
| --- | --- | --- |
| `pty-input` | `{ "id": "<command id>", "data": "<base64 bytes>" }` | Keyboard input forwarded to the host PTY. |
| `pty-resize` | `{ "id": "<command id>", "cols": 120, "rows": 40 }` | Resize the host PTY (`TIOCSWINSZ` + `SIGWINCH`). |
| `pty-interactive` | `{ "id": "<command id>" }` | The command is now interactive; clear the host timeout. |

The host accepts these messages only for a running PTY command that belongs to the same client.

---

## 7. Permissions and policy

Capabilities (all default **deny**):

| Capability | Grants |
| --- | --- |
| `execCommand` | Run ordinary commands |
| `runWorkflow` | Resolve and run host workflows |
| `sudoCommand` | Run client-composed root commands |
| `modifyAliases` | List/add/remove host aliases |
| `readHistory` | List/search host history |
| `modifyHistory` | Clear host history |
| `fileAccess` | Read/write/list files |

Policy file: `~/Library/Application Support/RunProcess/remote_access.yml` (or `RunProcess-Beta`).

- `allowedCapabilities` is an explicit allow-list.
- `blockedWords` are matched after shell tokenization: whitespace and `; | & ( ) { } \` $` split tokens; quotes are respected; path basenames are also compared.
- Both the raw command and any expanded workflow/alias command are validated.
- Capability checks happen on the **host**, not on the controlling Mac.

---

## 8. Host execution environment

Remote execution is host-owned. For each command the host reads its current settings on the main actor:

- `shell.path` → shell executable, default `/bin/zsh`
- `workingDirectory.default` → working directory
- `paths.customEnabled` + `paths.yml` → extra PATH entries (zsh only)
- `remote.maxCommandTimeout` → host maximum timeout, default 3600 seconds
- `pty.enabled` → fallback when a request omits `usePTY`

The command is executed as:

```
<shell> -l -c "<custom PATH prefix><command>"
```

The timeout is `min(requestedTimeout, hostMaximumTimeout)`, and cancellation kills the whole process group (`SIGTERM`, then `SIGKILL` after 200 ms).

For PTY execution the same shell command runs in a pseudo-terminal with `TERM=xterm-256color`, `COLORTERM=truecolor`, and a UTF-8 locale. A requested timeout of `0` disables the host timeout for interactive commands.

Remote aliases, workflows and history belong to the host. The client's local `aliases.yml`, `workflows.yml` and `history.yml` are not used for remote commands.

---

## 9. Audit log

The host appends a JSON object per executed remote command to:

`~/Library/Application Support/RunProcess/remote_audit.jsonl`

Fields:

| Field | Meaning |
| --- | --- |
| `id` | Audit entry UUID |
| `date` | ISO-8601 timestamp |
| `clientId` | Paired client id |
| `deviceName` | Client display name |
| `ip` | Client IP |
| `kind` | `command`, `workflow`, `sudo`, ... |
| `command` | Original/display command |
| `exitCode` | Process exit code |
| `duration` | Seconds |
| `cancelled` | Whether it was cancelled |
| `truncated` | Whether output hit the cap |

The host keeps the file under 2 MiB by trimming the older half when it grows.

---

## 10. Error mapping

| Condition | HTTP / wire | Client result |
| --- | --- | --- |
| Pairing proof wrong | HTTP 401 | Pairing failed |
| Pairing code locked/rate-limited | HTTP 429 | Pairing failed |
| Protocol version mismatch | `authVersion != 2`, or missing `auth-ok` | `error.remote.version.mismatch` / timeout |
| Unknown client / bad proof | `auth-error` | `error.remote.auth.failed` |
| Capability denied | `error(id, reason)` | `RemoteExecError.server` |
| Blocked word | `error(id, reason)` | `RemoteExecError.server` |
| Non-zero exit | `done(exit != 0)` | `RemoteExecError.commandFailed` |
| Cancel | `error(id, cancelled)` | `RemoteExecError.cancelled` |
| Timeout | `error(id, timeout)` | `RemoteExecError.timeout` |
| Connection dropped | transport error | `RemoteExecError.connection`; pending requests fail |
| Output cap | truncation marker + kill | error / truncated output |

---

## 11. Versioning and migration

- Current `authVersion` and protocol version: **2**.
- v1 pairings are **not** accepted. There is no downgrade path.
- Bonjour TXT and `server-challenge` both advertise version 2.
- After upgrading across a protocol change, both Macs must be updated and the host must be paired again.
- The client stores the token under the host's stable `serverId`, so changing IP/port keeps the pairing.
- The host persists `serverId` in `UserDefaults`; it is sent during pairing and in the challenge.
- `usePTY` is optional: older clients omit it and older hosts ignore it, keeping the pipe-based path.

---

## 12. Security boundaries

The protocol is designed for a trusted local network, not the public internet.

- `ws://` is plain TCP; the payload is encrypted by AES-GCM, but an observer can see connection metadata and the plaintext challenge/auth exchange.
- The pairing proof is derived from a **6-digit** code. An attacker who captures a pairing exchange can attempt an offline brute force. The host rate-limits sessions and locks the code, but offline attempts are outside the host's control. Prefer pairing on a trusted network.
- The pairing response token is encrypted, and `authKey`/`token` never travel in clear text.
- The host stores `authKey` in the Keychain; the client stores `token` in the Keychain.
- Removing a paired client deletes its `authKey`, disconnects its active channel, and kills its running commands.
- Turning off **Allow Remote Control** cancels listeners, disconnects active channels, clears pending sessions, and kills running commands.
- Pending secure sessions are one-time, IP-bound, and expire after 300 seconds.
- The first encrypted frame is used only for binding; a replayed first frame cannot bind a second channel after the pending session is removed.
- Root commands are still gated by `sudoCommand`; the host decodes the base64 payload and validates the real command.
- Output is capped on both ends to limit memory/network abuse.
- The app does **not** use TLS (`wss://`). If you need transport-level protection against a local observer, run the app only on a trusted network or add a TLS layer in `RemoteLinkKit`.

---

## 13. Implementation map

| Area | File |
| --- | --- |
| Pairing v2 models, auth keys, encrypted response | `RunProcess/Models/RemotePairingV2.swift` |
| Host listener, pairing HTTP, auth, exec dispatcher | `RunProcess/Services/RemoteServerManager.swift` |
| Client persistent channel, multiplexing, streaming, cancel | `RunProcess/Services/RemoteClient.swift` |
| Connection setup and challenge/auth | `RunProcess/Services/RemoteConnectionManager.swift` |
| `exec-v2` schema | `RunProcess/Models/RemoteExecPayload.swift` |
| Capabilities, blocked words | `RunProcess/Models/RemoteAccessPolicy.swift` |
| Root command composition/parsing | `RunProcess/Utils/RemoteCommandComposer.swift` |
| Host execution environment | `RunProcess/Services/RemoteExecutionEnvironment.swift` |
| Audit log | `RunProcess/Services/RemoteAuditLog.swift` |
| Frame/cipher/channel | `RemoteLinkKit` package: `Frame`, `FrameCodec`, `AESGCMCipher`, `SecureChannel` |

---

## 14. Test strategy

- Pure unit tests cover key derivation, HMAC proofs, encrypted pairing responses, root command round-trips, payload compatibility and legacy host YAML.
- `RunProcessTests/RemoteIntegrationTests.swift` starts a real host on random high ports and runs a full pairing/auth/execute loop. It is opt-in:

```bash
RUN_REMOTE_INTEGRATION_TESTS=1 xcodebuild test ...
```

or set `RUN_REMOTE_INTEGRATION_TESTS=1` in the test scheme's environment.

The integration test is skipped by default to avoid fighting a running app for fixed ports.

---

## 15. Sequence overview

```
Client                                      Host
  |                                            |
  |-- GET /pair/hello ------------------------>|
  |<------------- {serverId,nonce,sessionId} --|
  |                                            |
  |-- POST /pair/verify {proof,sessionId} ---->|
  |<------------- {ciphertext: token} ---------|
  |                                            |
  |-- WebSocket ws://host:52731/ws ----------->|
  |<------------- plaintext server-challenge --|
  |-- plaintext client-auth-v2 {proof} ------->|
  |<------------- plaintext auth-ok -----------|
  |                                            |
  |-- encrypted client-hello (seq 0) --------->|  binds pending session
  |<------------- encrypted secure-ready ------|
  |                                            |
  |-- encrypted exec-v2 {id,cmd,...} --------->|
  |<------------- encrypted output frames -----|
  |<------------- encrypted done/error --------|
```
