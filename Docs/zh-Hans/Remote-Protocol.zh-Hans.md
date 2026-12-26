# RunProcess 远程协议 v2

> [English](../en/Remote-Protocol.md) · 简体中文 · [繁體中文](../zh-Hant/Remote-Protocol.zh-Hant.md)

状态：**v2**，随 RunProcess 3.6.3 发布。

本文描述两台 RunProcess 之间的应用层协议：

- **被控端（Host）** —— 被操作的那台 Mac。负责监听、配对、权限控制和执行命令。
- **控制端（Client）** —— 操作被控端的 Mac。配对一次后维持加密通道，发送执行请求。

协议由 App 与 `RemoteLinkKit` 包共同实现。App 层的配对/认证代码位于 `RunProcess/Models/RemotePairingV2.swift`、`RunProcess/Services/RemoteClient.swift` 和 `RunProcess/Services/RemoteServerManager.swift`。

> 这不是 TLS。`ws://` 仍然是明文 TCP/WebSocket；机密性和完整性由应用层 AES-256-GCM 通道提供。发现阶段默认信任局域网，安全边界见 [第 12 节](#12-安全边界)。

---

## 1. 角色与传输

| 项目 | 值 |
| --- | --- |
| 被控端 WebSocket 端口 | `52731`（默认，TCP） |
| 被控端配对端口 | `52732`（默认，HTTP/1.1） |
| WebSocket 路径 | `/ws`（客户端默认；服务端目前不校验路径） |
| Bonjour 服务 | `_runprocess._tcp` |
| Bonjour TXT | `version=2`、`name=<主机名>`、`serverId=<稳定 UUID>` |
| 配对协议 | `http://`（不是 HTTPS） |
| 数据通道 | WebSocket 二进制消息 |

被控端通过 Bonjour 广播自己。同一个监听器同时接受 WebSocket 连接。发现结果里会过滤掉本机自己的服务名。

**同一条 WebSocket 连接**同时用于：

1. 明文 challenge / 认证交换；
2. 加密命令通道。

认证后不会关闭再重开连接。这消除了客户端错过 challenge、或首条命令在二次握手中丢失的竞态。

---

## 2. 配对（HTTP）

配对发生在 WebSocket 通道建立之前，两端通过 HTTP/1.1 交换 JSON。

### 2.1 `GET /pair/hello`

请求：无 body。

响应：`200 application/json`

```json
{
  "serverId": "runprocess-<uuid>",
  "nonce": "<64 位 hex>",
  "supportedCiphers": [1],
  "serverName": "Haoran's Mac",
  "authVersion": 2,
  "sessionId": "<uuid>"
}
```

| 字段 | 含义 |
| --- | --- |
| `serverId` | 稳定的被控端身份，保存在被控端 `UserDefaults`。用于配对 proof，也作为客户端 Keychain 账号。 |
| `nonce` | 32 字节随机数，hex。每个配对会话新生成。 |
| `supportedCiphers` | 支持的加密套件。`1` = AES-256-GCM。 |
| `serverName` | 显示名。 |
| `authVersion` | `2`。客户端看到其他值必须拒绝继续。 |
| `sessionId` | 本次配对会话的 ID，`/pair/verify` 必须原样带回。 |

被控端最多保留 8 个并发配对会话，每个有效期 600 秒。`/pair/hello` 全局限速为每秒 1 次，配对码通知也会节流。

### 2.2 配对码

- 6 位十进制数字。
- 有效期 600 秒。
- 连续失败 5 次锁定 60 秒。
- 累计失败 10 次作废。
- 配对码本身不会上网。它只作为密钥派生和 HMAC proof 的输入。

被控端通过系统通知显示配对码；通知被拒绝或投递失败时，改用应用内弹窗。

### 2.3 密钥派生

全部使用 HKDF-SHA256。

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

token    = 32 字节随机数，hex（64 字符）
clientId = SHA256(UTF8(token)) hex
authKey  = HKDF(
    IKM  = UTF8(token),
    salt = "RunProcess-AuthKey-v2",
    info = "RunProcess-AuthKey-v2",
    len  = 32
)
```

- **客户端**把 `token` 存进 Keychain，账号为被控端的稳定 `serverId`。
- **被控端**把 `clientId` 存进 `paired_clients.yml`，把 `authKey` 存进 Keychain，账号为 `client-auth-<clientId>`。
- `clientId` 只是索引，不是凭据。
- `token` 和 `authKey` 都不会明文上网。

### 2.4 `POST /pair/verify`

请求 body：

```json
{
  "proof": "<HMAC hex>",
  "cipherId": 1,
  "deviceName": "Haoran's MacBook",
  "sessionId": "<hello 里的值>"
}
```

`sessionId` 在旧客户端上可以省略，但 v2 客户端必须发送。缺省时被控端使用最近的配对会话。

被控端流程：

1. 找到配对会话，检查过期/锁定/已消费；
2. 重新计算 `pairKey` 和 `proof`；
3. 常数时间比较；
4. 标记配对码已消费并移除会话；
5. 生成 `token`、`clientId`、`authKey`；
6. 在返回响应**之前同步**保存客户端记录和 authKey。

成功响应：`200 application/json`

```json
{
  "authVersion": 2,
  "serverId": "runprocess-<uuid>",
  "ciphertext": "<base64>"
}
```

`ciphertext` 是 AES-256-GCM `combined`（12 字节 nonce + 密文 + 16 字节 tag），明文为：

```json
{ "token": "<64 hex>", "deviceId": "runprocess-<uuid>" }
```

加密细节：

- key = `wrapKey`
- AAD = `UTF8("RunProcess-PairWrap-v2")`
- 响应里不会出现明文 token。

HTTP 状态码：

| 状态 | 含义 |
| --- | --- |
| `200` | 成功 |
| `400` | 请求格式错误，或会话未知/过期/已消费 |
| `401` | proof 不匹配 |
| `429` | 配对码锁定，或 hello 被限速 |
| `404` | 未知路径 |
| `500` | 被控端内部错误 |

HTTP 配对限制：请求缓冲上限 2 MiB，body 上限 1 MiB。

---

## 3. WebSocket 认证

### 3.1 明文 challenge

WebSocket 升级完成后，被控端先发送一条**明文 JSON**（没有帧头、没有加密）：

```json
{
  "type": "custom",
  "customType": "server-challenge",
  "payload": "<base64 of {serverNonce,cipherId,authVersion,serverId}>"
}
```

解码后的 payload：

```json
{
  "serverNonce": "<64 hex>",
  "cipherId": 1,
  "authVersion": 2,
  "serverId": "runprocess-<uuid>"
}
```

客户端必须在 `connect()` **之前**安装接收处理器，因为 challenge 可能在 `connect()` 返回前就到达。

### 3.2 `client-auth-v2`

客户端回复明文 custom 消息：

```json
{
  "type": "custom",
  "customType": "client-auth-v2",
  "payload": "<base64 of {clientId,clientNonce,proof}>"
}
```

解码后的 payload：

```json
{
  "clientId": "<SHA256(token) hex>",
  "clientNonce": "<64 hex>",
  "proof": "<HMAC hex>"
}
```

proof 为：

```
HMAC-SHA256(
  key  = authKey,
  data = UTF8("RunProcess-Auth-v2") || clientNonceBytes || serverNonceBytes
)
```

被控端用保存的 `authKey` 验证 proof。它**不会**把 token 或其 hash 当作凭据接收。

成功后派生：

```
sessionKey = HKDF(
  IKM  = authKey,
  salt = clientNonceBytes || serverNonceBytes,
  info = "RunProcess-Session-v2",
  len  = 32
)
```

并发送明文 `auth-ok`。失败则发送 `auth-error` 并关闭连接。

被控端为 `clientId` 保存一个待绑定的安全会话：

- TTL：**300 秒**
- 绑定客户端 IP
- 一次性：加密通道绑定后立刻删除
- 新认证会清理/限制数量

### 3.3 同一条连接升级为加密通道

收到 `auth-ok` 后：

1. 客户端用 `sessionKey` 在**同一条 transport** 上创建 `SecureChannel`；
2. 安装消息处理器、启动通道，并发送第一条加密帧 `custom("client-hello")`，序号 `0`；
3. 被控端解密这条首帧来识别待绑定会话，确认类型是 `client-hello`，删除待绑定会话，挂上 `SecureChannel`，并把自己的第一条加密消息 `custom("secure-ready")` 发给客户端；
4. 客户端等到 `secure-ready` 后才发送任何命令。

第一条加密帧只用于绑定，不会交给请求分发器。因此它必须是无副作用的 `client-hello`。

如果 5 秒内没有收到 `secure-ready`，客户端关闭连接。

### 3.4 心跳

- 客户端每 20 秒发送 `ping(timestamp)`。
- 被控端回复 `pong(timestamp)`。
- 如果 60 秒没有收到 `pong`，客户端认为通道已死，失败所有在途请求，并在下一次请求时重连。

---

## 4. 安全通道与帧格式

绑定完成后，所有消息都是加密帧。

### 4.1 帧布局

```
偏移   长度  字段
0      1     version（1）
1      1     frame type（见下表）
2      2     cipherId（大端，1 = AES-256-GCM）
4      4     seq（大端）
8      4     payload length（大端）
12     N     payload（AES-256-GCM 密封后的消息 JSON）
```

- 最大 payload：**16 MiB**（`Frame.maxPayloadSize`）。
- 每个通道的 `seq` 从 `0` 开始，每发一帧加一。
- 接收端保留 1024 个序号的重放窗口。

### 4.2 加密

- 加密套件：AES-256-GCM，`sessionKey` 32 字节。
- Nonce：12 字节 = 4 字节大端 `seq` + 8 个零字节。
- AAD：帧头前 **8** 字节，即 `version || type || cipherId(2) || seq(4)`；length 不参与认证。
- 明文：`ClientMessage` 或 `ServerMessage` 的 JSON。
- 接收端校验解码后消息的帧类型与帧头类型一致。

### 4.3 帧类型

| 值 | 类型 | 方向 |
| --- | --- | --- |
| `0x01` | `exec` | 客户端 → 被控端 |
| `0x02` | `cancel` | 客户端 → 被控端 |
| `0x03` | `ping` | 客户端 → 被控端 |
| `0x04` | `pong` | 被控端 → 客户端 |
| `0x05` | `output` | 被控端 → 客户端 |
| `0x06` | `done` | 被控端 → 客户端 |
| `0x07` | `error` | 被控端 → 客户端 |
| `0x08` | `cwd` | 被控端 → 客户端（保留，目前不发送） |
| `0x09` | `handshake` | 双向，`custom` 使用 |
| `0x0A` | `auth` | 双向（保留） |

`custom` 消息复用 `handshake` 帧类型，通过 payload 里的 `customType` 区分业务。

---

## 5. 消息

所有消息都是 JSON。二进制字段默认是 base64 字符串。

### 5.1 `ClientMessage`

| 类型 | 字段 | 说明 |
| --- | --- | --- |
| `exec` | `id`, `cmd`, `timeout` | 旧版路径，能力 `execCommand`；v2 客户端使用 `exec-v2`。 |
| `cancel` | `id` | 取消指定命令。 |
| `ping` | `timestamp` | 1970 年以来的秒数。 |
| `custom` | `customType`, `payload`(base64) | `client-auth-v2`、`client-hello`、`exec-v2` 等。 |

### 5.2 `ServerMessage`

| 类型 | 字段 | 说明 |
| --- | --- | --- |
| `output` | `id`, `stream`(`stdout`/`stderr`), `data`(base64) | 命令运行期间流式输出。 |
| `done` | `id`, `exit`(int32), `cwd` | 退出码；`cwd` 目前固定为 `"/"`。 |
| `error` | `id`(可选), `message` | `id == nil` 表示通道级错误。 |
| `pong` | `timestamp` | 回显 ping 时间。 |
| `cwd` | `path` | 保留/旧版，目前不发送。 |
| `custom` | `customType`, `payload`(base64) | `server-challenge`、`auth-ok`、`auth-error`、`secure-ready`、`server-shutdown`（保留）。 |

---

## 6. `exec-v2`

`exec-v2` 是 `customType = "exec-v2"` 的 custom 消息，payload 为 JSON 对象。

### 6.1 字段

| 字段 | 类型 | 必填 | 含义 |
| --- | --- | --- | --- |
| `id` | string | 是 | 命令 ID（UUID），用于路由 output/cancel/done。 |
| `cmd` | string | 是 | 要执行的命令；`sudo` 时是客户端拼好的 root 脚本。 |
| `kind` | string | 是 | `command`、`sudo`、`workflow`、`alias`、`history`、`file`。 |
| `timeout` | number | 是 | 请求超时（秒），被控端会夹到自己的上限。 |
| `validationCommand` | string? | 否 | 当 `cmd` 是包装命令时，用于策略校验的原始用户命令。 |
| `action` | string? | 否 | `alias`/`history`/`file` 的动作。 |
| `name` | string? | 否 | 工作流名、别名名或文件路径。 |
| `value` | string? | 否 | 别名展开内容或文件内容。 |
| `query` | string? | 否 | 历史搜索词。 |
| `limit` | number? | 否 | 历史返回条数。 |
| `resolve` | bool? | 否 | 为 true 时，被控端用自己的工作流/别名展开 `command`。 |
| `usePTY` | bool? | 否 | 在被控端用伪终端执行命令。省略时沿用被控端自己的 PTY 模式设置。 |

### 6.2 `command`

默认类型。

1. 如果 `resolve == true`，被控端先用自己的 `workflows.yml` 匹配命令第一个 token 对应的工作流。
   - 命中：能力 `runWorkflow`，校验调用和工作流正文，执行工作流正文。
2. 否则被控端用自己的 `AliasStore` 展开别名。
   - 能力 `execCommand`
   - 校验原始命令和展开后的命令（含违禁词）。
3. 使用被控端的 shell、工作目录和自定义 PATH 执行。

控制端不得为远程命令展开本机的别名/工作流。

选择 PTY 执行时（`usePTY: true`，或省略且被控端开启了 PTY 模式），被控端通过伪终端执行命令，并把终端原始字节作为 `output` 流式返回。`timeout` 为 `0` 表示交互式命令不设被控端超时。

### 6.3 `sudo`

root 命令由**控制端**拼好，再交给被控端校验和执行。

客户端格式（前后缀是协议的一部分，必须完全一致）：

```
/usr/bin/osascript -e 'do shell script "printf %s <base64(command)> | /usr/bin/base64 -D | /bin/zsh -l -s" with administrator privileges'
```

被控端：

1. 从精确的前缀/后缀之间提取 base64；
2. 按 UTF-8 解码；
3. 对解码后的真实命令**和** `validationCommand` 同时做 `sudoCommand` 与违禁词校验；
4. 用被控端 shell 原样执行 `cmd`。

格式不匹配时直接拒绝。这样客户端不能把违禁命令藏在 base64 里、再用干净的 `validationCommand` 绕过检查。

本机 sudo 密码永远不会发送。

### 6.4 `workflow`

- `name` 指定被控端 `workflows.yml` 里的工作流。
- 能力 `runWorkflow`。
- 被控端校验工作流正文后执行其命令。
- 目前不插值参数。

### 6.5 `alias`

- `action = list | add | remove`
- `name` = 别名，`value` = 展开内容（`add` 时）
- 能力 `modifyAliases`
- 返回文本输出和 `done`。

### 6.6 `history`

- `action = list | search | clear`
- `query`、`limit` 用于 `search`/`list`。
- `list`/`search`：能力 `readHistory`；返回 JSON 数组：

```json
[
  { "command": "git status", "count": 12, "lastUsed": "2026-12-10T12:34:56Z" }
]
```

- `clear`：能力 `modifyHistory`。

### 6.7 `file`

- `action = read | write | list`
- `name` = 路径
- `value` = `write` 的内容
- 能力 `fileAccess`
- `read` 上限 8 MiB，超过直接拒绝。
- `write` 使用原子写入。
- `list` 返回排序后的文件名，每行一个。

### 6.8 结果语义

- 命令运行期间通过 `output` 帧流式返回 stdout/stderr。
- `done(exit)` 结束请求。
- `error(id)` 以错误结束请求。
- 被控端单条命令输出上限：**8 MiB**；超过时发送截断标记并杀掉进程组。
- 客户端输出上限：**8 MiB**；超过时取消命令。

退出码：

| 码 | 含义 |
| --- | --- |
| 进程退出码 | 正常命令结束 |
| `130` | 被客户端取消 |
| `124` | 被控端超时 |

取消/超时时被控端发送 `error(id, message)` 而不是 `done`；客户端分别映射为 `RemoteExecError.cancelled` 和 `RemoteExecError.timeout`。

### 6.9 PTY 控制

命令以 `usePTY` 运行时，客户端会在同一条加密通道上发送额外的 `custom` 消息：

| `customType` | payload（JSON） | 含义 |
| --- | --- | --- |
| `pty-input` | `{ "id": "<命令 ID>", "data": "<base64 字节>" }` | 转发到被控端 PTY 的键盘输入。 |
| `pty-resize` | `{ "id": "<命令 ID>", "cols": 120, "rows": 40 }` | 调整被控端 PTY 大小（`TIOCSWINSZ` + `SIGWINCH`）。 |
| `pty-interactive` | `{ "id": "<命令 ID>" }` | 命令已进入交互模式，取消被控端超时。 |

被控端只接受属于同一客户端、且正在运行的 PTY 命令的控制消息。

---

## 7. 权限与策略

能力（默认全部**拒绝**）：

| 能力 | 授予 |
| --- | --- |
| `execCommand` | 执行普通命令 |
| `runWorkflow` | 解析并执行被控端工作流 |
| `sudoCommand` | 执行控制端拼好的 root 命令 |
| `modifyAliases` | 查看/新增/删除被控端别名 |
| `readHistory` | 查看/搜索被控端历史 |
| `modifyHistory` | 清空被控端历史 |
| `fileAccess` | 读/写/列文件 |

策略文件：`~/Library/Application Support/RunProcess/remote_access.yml`（预览版为 `RunProcess-Beta`）。

- `allowedCapabilities` 是显式白名单。
- `blockedWords` 在 shell token 化后匹配：空白和 `; | & ( ) { } \` $` 会切分 token，引号内不切；同时比较路径 basename。
- 原始命令和展开后的工作流/别名命令都会校验。
- 能力检查在**被控端**进行，不在控制端。

---

## 8. 被控端执行环境

远程执行由被控端掌握。每条命令都会在主 actor 上读取被控端当前设置：

- `shell.path` → shell 可执行文件，默认 `/bin/zsh`
- `workingDirectory.default` → 工作目录
- `paths.customEnabled` + `paths.yml` → 追加 PATH（仅 zsh）
- `remote.maxCommandTimeout` → 被控端最大超时，默认 3600 秒
- `pty.enabled` → 请求未提供 `usePTY` 时的默认值

实际执行：

```
<shell> -l -c "<custom PATH prefix><command>"
```

超时取 `min(请求超时, 被控端最大超时)`；取消会杀掉整个进程组（`SIGTERM`，200 ms 后 `SIGKILL`）。

PTY 执行时，同一条 shell 命令在伪终端中运行，环境包含 `TERM=xterm-256color`、`COLORTERM=truecolor` 和 UTF-8 locale。交互式命令请求 `timeout: 0` 时不设被控端超时。

远程别名、工作流、历史都属于被控端。控制端本地的 `aliases.yml`、`workflows.yml`、`history.yml` 不参与远程命令。

---

## 9. 审计日志

被控端把每条远程命令追加为一行 JSON：

`~/Library/Application Support/RunProcess/remote_audit.jsonl`

字段：

| 字段 | 含义 |
| --- | --- |
| `id` | 审计条目 UUID |
| `date` | ISO-8601 时间 |
| `clientId` | 已配对客户端 ID |
| `deviceName` | 客户端显示名 |
| `ip` | 客户端 IP |
| `kind` | `command`、`workflow`、`sudo` 等 |
| `command` | 原始/展示命令 |
| `exitCode` | 退出码 |
| `duration` | 耗时（秒） |
| `cancelled` | 是否取消 |
| `truncated` | 输出是否被截断 |

文件超过 2 MiB 时会保留最近一半。

---

## 10. 错误映射

| 情况 | HTTP / 线上消息 | 客户端结果 |
| --- | --- | --- |
| 配对 proof 错误 | HTTP 401 | 配对失败 |
| 配对码锁定/限速 | HTTP 429 | 配对失败 |
| 协议版本不匹配 | `authVersion != 2`，或等不到 `auth-ok` | `error.remote.version.mismatch` / 超时 |
| 未知客户端 / proof 错误 | `auth-error` | `error.remote.auth.failed` |
| 能力被拒 | `error(id, reason)` | `RemoteExecError.server` |
| 违禁词 | `error(id, reason)` | `RemoteExecError.server` |
| 非零退出 | `done(exit != 0)` | `RemoteExecError.commandFailed` |
| 取消 | `error(id, cancelled)` | `RemoteExecError.cancelled` |
| 超时 | `error(id, timeout)` | `RemoteExecError.timeout` |
| 连接断开 | transport error | `RemoteExecError.connection`；在途请求失败 |
| 输出超限 | 截断标记 + 杀进程 | 错误 / 截断输出 |

---

## 11. 版本与迁移

- 当前 `authVersion` 和协议版本：**2**。
- 不接受 v1 配对，没有降级路径。
- Bonjour TXT 和 `server-challenge` 都会声明版本 2。
- 跨协议升级后，两端都要更新，并重新配对。
- 客户端按被控端稳定 `serverId` 保存 token，因此换 IP/端口不会丢失配对。
- 被控端把 `serverId` 持久化在 `UserDefaults`，配对和 challenge 都会带上。
- `usePTY` 是可选字段：旧客户端不发送，旧被控端会忽略，仍走管道执行路径。

---

## 12. 安全边界

协议面向**可信局域网**，不适合直接暴露到公网。

- `ws://` 是明文 TCP；payload 由 AES-GCM 加密，但观察者仍能看到连接元数据和明文 challenge/认证交换。
- 配对 proof 由 **6 位**配对码派生。抓到一次配对交换的攻击者可以离线爆破。被控端会限速和锁定配对码，但离线尝试不受被控端控制。建议在可信网络里配对。
- 配对响应里的 token 已加密，`authKey`/`token` 不会明文上网。
- 被控端把 `authKey` 存 Keychain；客户端把 `token` 存 Keychain。
- 删除已配对客户端会删除其 `authKey`、断开活跃通道并杀掉运行中的命令。
- 关闭「允许远程控制」会取消监听、断开活跃通道、清理待绑定会话并杀掉运行中的命令。
- 待绑定安全会话一次性、绑定 IP、300 秒过期。
- 第一条加密帧只用于绑定；待绑定会话删除后，重放首帧不能再次建链。
- root 命令仍受 `sudoCommand` 限制；被控端会解码 base64 并校验真实命令。
- 两端都有输出上限，限制内存/网络滥用。
- App **没有**使用 TLS（`wss://`）。如果需要对局域网观察者提供传输层保护，请在可信网络使用，或在 `RemoteLinkKit` 里加 TLS 层。

---

## 13. 实现位置

| 区域 | 文件 |
| --- | --- |
| 配对 v2 模型、认证密钥、加密响应 | `RunProcess/Models/RemotePairingV2.swift` |
| 被控端监听、配对 HTTP、认证、exec 分发 | `RunProcess/Services/RemoteServerManager.swift` |
| 客户端常驻通道、多路复用、流式输出、取消 | `RunProcess/Services/RemoteClient.swift` |
| 连接建立与 challenge/认证 | `RunProcess/Services/RemoteConnectionManager.swift` |
| `exec-v2` schema | `RunProcess/Models/RemoteExecPayload.swift` |
| 能力、违禁词 | `RunProcess/Models/RemoteAccessPolicy.swift` |
| root 命令拼接/解析 | `RunProcess/Utils/RemoteCommandComposer.swift` |
| 被控端执行环境 | `RunProcess/Services/RemoteExecutionEnvironment.swift` |
| 审计日志 | `RunProcess/Services/RemoteAuditLog.swift` |
| 帧/加密/通道 | `RemoteLinkKit` 包：`Frame`、`FrameCodec`、`AESGCMCipher`、`SecureChannel` |

---

## 14. 测试策略

- 纯单元测试覆盖密钥派生、HMAC proof、配对响应加密、root 命令往返、payload 兼容和旧 host YAML。
- `RunProcessTests/RemoteIntegrationTests.swift` 会在随机高位端口起真实被控端，跑完整的配对/认证/执行链路。它默认跳过，需显式开启：

```bash
RUN_REMOTE_INTEGRATION_TESTS=1 xcodebuild test ...
```

或在测试 scheme 的环境变量里设置 `RUN_REMOTE_INTEGRATION_TESTS=1`。

默认跳过是为了避免和正在运行的 App 抢固定端口。

---

## 15. 时序概览

```
客户端                                      被控端
  |                                            |
  |-- GET /pair/hello ------------------------>|
  |<------------- {serverId,nonce,sessionId} --|
  |                                            |
  |-- POST /pair/verify {proof,sessionId} ---->|
  |<------------- {ciphertext: token} ---------|
  |                                            |
  |-- WebSocket ws://host:52731/ws ----------->|
  |<------------- 明文 server-challenge -------|
  |-- 明文 client-auth-v2 {proof} ------------>|
  |<------------- 明文 auth-ok ----------------|
  |                                            |
  |-- 加密 client-hello (seq 0) -------------->|  绑定待认证会话
  |<------------- 加密 secure-ready -----------|
  |                                            |
  |-- 加密 exec-v2 {id,cmd,...} -------------->|
  |<------------- 加密 output 帧 --------------|
  |<------------- 加密 done/error -------------|
```
