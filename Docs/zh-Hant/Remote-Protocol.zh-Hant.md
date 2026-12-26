# RunProcess 遠端協定 v2

> [English](../en/Remote-Protocol.md) · [简体中文](../zh-Hans/Remote-Protocol.zh-Hans.md) · 繁體中文

狀態：**v2**，隨 RunProcess 3.6.3 發布。

本文描述兩台 RunProcess 之間的應用層協定：

- **被控端（Host）** —— 被操作的那台 Mac。負責監聽、配對、權限控制和執行指令。
- **控制端（Client）** —— 操作被控端的 Mac。配對一次後維持加密通道，傳送執行請求。

協定由 App 與 `RemoteLinkKit` 包共同實現。App 層的配對/認證代碼位於 `RunProcess/Models/RemotePairingV2.swift`、`RunProcess/Services/RemoteClient.swift` 和 `RunProcess/Services/RemoteServerManager.swift`。

> 這不是 TLS。`ws://` 仍然是明文 TCP/WebSocket；機密性和完整性由應用層 AES-256-GCM 通道提供。發現階段預設信任區域網路，安全邊界見 [第 12 節](#12-安全邊界)。

---

## 1. 角色與傳輸

| 項目 | 值 |
| --- | --- |
| 被控端 WebSocket 連接埠 | `52731`（預設，TCP） |
| 被控端配對連接埠 | `52732`（預設，HTTP/1.1） |
| WebSocket 路徑 | `/ws`（用戶端預設；伺服器端目前不驗證路徑） |
| Bonjour 服務 | `_runprocess._tcp` |
| Bonjour TXT | `version=2`、`name=<主機名>`、`serverId=<穩定 UUID>` |
| 配對協定 | `http://`（不是 HTTPS） |
| 資料通道 | WebSocket 二進位訊息 |

被控端透過 Bonjour 廣播自己。同一個監聽器同時接受 WebSocket 連線。發現結果里會過濾掉本機自己的服務名。

**同一條 WebSocket 連線**同時用於：

1. 明文 challenge / 認證交換；
2. 加密指令通道。

認證後不會關閉再重開連線。這消除了用戶端錯過 challenge、或首條指令在二次握手中遺失的競爭條件。

---

## 2. 配對（HTTP）

配對發生在 WebSocket 通道建立之前，兩端透過 HTTP/1.1 交換 JSON。

### 2.1 `GET /pair/hello`

請求：無 body。

回應：`200 application/json`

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

| 欄位 | 含義 |
| --- | --- |
| `serverId` | 穩定的被控端身分，儲存在被控端 `UserDefaults`。用於配對 proof，也作為用戶端 Keychain 帳號。 |
| `nonce` | 32 位元組隨機數，hex。每個配對工作階段新生成。 |
| `supportedCiphers` | 支援的加密套件。`1` = AES-256-GCM。 |
| `serverName` | 顯示名。 |
| `authVersion` | `2`。用戶端看到其他值必須拒絕繼續。 |
| `sessionId` | 本次配對工作階段的 ID，`/pair/verify` 必須原樣帶回。 |

被控端最多保留 8 個並發配對工作階段，每個有效期 600 秒。`/pair/hello` 全局限速為每秒 1 次，配對碼通知也會節流。

### 2.2 配對碼

- 6 位十進制數字。
- 有效期 600 秒。
- 連續失敗 5 次鎖定 60 秒。
- 累計失敗 10 次作廢。
- 配對碼本身不會上網。它只作為金鑰派生和 HMAC proof 的輸入。

被控端透過系統通知顯示配對碼；通知被拒絕或投遞失敗時，改用應用內彈窗。

### 2.3 金鑰派生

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

token    = 32 位元組隨機數，hex（64 字元）
clientId = SHA256(UTF8(token)) hex
authKey  = HKDF(
    IKM  = UTF8(token),
    salt = "RunProcess-AuthKey-v2",
    info = "RunProcess-AuthKey-v2",
    len  = 32
)
```

- **用戶端**把 `token` 存進 Keychain，帳號為被控端的穩定 `serverId`。
- **被控端**把 `clientId` 存進 `paired_clients.yml`，把 `authKey` 存進 Keychain，帳號為 `client-auth-<clientId>`。
- `clientId` 只是索引，不是憑據。
- `token` 和 `authKey` 都不會明文上網。

### 2.4 `POST /pair/verify`

請求 body：

```json
{
  "proof": "<HMAC hex>",
  "cipherId": 1,
  "deviceName": "Haoran's MacBook",
  "sessionId": "<hello 里的值>"
}
```

`sessionId` 在舊用戶端上可以省略，但 v2 用戶端必須傳送。預設時被控端使用最近的配對工作階段。

被控端流程：

1. 找到配對工作階段，檢查過期/鎖定/已消費；
2. 重新計算 `pairKey` 和 `proof`；
3. 常數時間比較；
4. 標記配對碼已消費並移除工作階段；
5. 生成 `token`、`clientId`、`authKey`；
6. 在傳回回應**之前同步**儲存用戶端記錄和 authKey。

成功回應：`200 application/json`

```json
{
  "authVersion": 2,
  "serverId": "runprocess-<uuid>",
  "ciphertext": "<base64>"
}
```

`ciphertext` 是 AES-256-GCM `combined`（12 位元組 nonce + 密文 + 16 位元組 tag），明文為：

```json
{ "token": "<64 hex>", "deviceId": "runprocess-<uuid>" }
```

加密細節：

- key = `wrapKey`
- AAD = `UTF8("RunProcess-PairWrap-v2")`
- 回應里不會出現明文 token。

HTTP 狀態碼：

| 狀態 | 含義 |
| --- | --- |
| `200` | 成功 |
| `400` | 請求格式錯誤，或工作階段未知/過期/已消費 |
| `401` | proof 不匹配 |
| `429` | 配對碼鎖定，或 hello 被限速 |
| `404` | 未知路徑 |
| `500` | 被控端內部錯誤 |

HTTP 配對限制：請求緩衝上限 2 MiB，body 上限 1 MiB。

---

## 3. WebSocket 認證

### 3.1 明文 challenge

WebSocket 升級完成後，被控端先傳送一條**明文 JSON**（沒有幀頭、沒有加密）：

```json
{
  "type": "custom",
  "customType": "server-challenge",
  "payload": "<base64 of {serverNonce,cipherId,authVersion,serverId}>"
}
```

解碼後的 payload：

```json
{
  "serverNonce": "<64 hex>",
  "cipherId": 1,
  "authVersion": 2,
  "serverId": "runprocess-<uuid>"
}
```

用戶端必須在 `connect()` **之前**安裝接收處理常式，因為 challenge 可能在 `connect()` 傳回前就到達。

### 3.2 `client-auth-v2`

用戶端回復明文 custom 訊息：

```json
{
  "type": "custom",
  "customType": "client-auth-v2",
  "payload": "<base64 of {clientId,clientNonce,proof}>"
}
```

解碼後的 payload：

```json
{
  "clientId": "<SHA256(token) hex>",
  "clientNonce": "<64 hex>",
  "proof": "<HMAC hex>"
}
```

proof 為：

```
HMAC-SHA256(
  key  = authKey,
  data = UTF8("RunProcess-Auth-v2") || clientNonceBytes || serverNonceBytes
)
```

被控端用儲存的 `authKey` 驗證 proof。它**不會**把 token 或其 hash 當作憑據接收。

成功後派生：

```
sessionKey = HKDF(
  IKM  = authKey,
  salt = clientNonceBytes || serverNonceBytes,
  info = "RunProcess-Session-v2",
  len  = 32
)
```

併傳送明文 `auth-ok`。失敗則傳送 `auth-error` 並關閉連線。

被控端為 `clientId` 儲存一個待綁定的安全工作階段：

- TTL：**300 秒**
- 綁定用戶端 IP
- 一次性：加密通道綁定後立刻刪除
- 新認證會清理/限制數量

### 3.3 同一條連線升級為加密通道

收到 `auth-ok` 後：

1. 用戶端用 `sessionKey` 在**同一條 transport** 上建立 `SecureChannel`；
2. 安裝訊息處理常式、啓動通道，併傳送第一條加密幀 `custom("client-hello")`，序號 `0`；
3. 被控端解密這條首幀來識別待綁定工作階段，確認類型是 `client-hello`，刪除待綁定工作階段，掛上 `SecureChannel`，並把自己的第一條加密訊息 `custom("secure-ready")` 發給用戶端；
4. 用戶端等到 `secure-ready` 後才傳送任何指令。

第一條加密幀只用於綁定，不會交給請求分發器。因此它必須是無副作用的 `client-hello`。

如果 5 秒內沒有收到 `secure-ready`，用戶端關閉連線。

### 3.4 心跳

- 用戶端每 20 秒傳送 `ping(timestamp)`。
- 被控端回復 `pong(timestamp)`。
- 如果 60 秒沒有收到 `pong`，用戶端認為通道已死，失敗所有在途請求，並在下一次請求時重連。

---

## 4. 安全通道與幀格式

綁定完成後，所有訊息都是加密幀。

### 4.1 幀佈局

```
偏移   長度  欄位
0      1     version（1）
1      1     frame type（見下表）
2      2     cipherId（大端，1 = AES-256-GCM）
4      4     seq（大端）
8      4     payload length（大端）
12     N     payload（AES-256-GCM 密封後的訊息 JSON）
```

- 最大 payload：**16 MiB**（`Frame.maxPayloadSize`）。
- 每個通道的 `seq` 從 `0` 開始，每發一幀加一。
- 接收端保留 1024 個序號的重放窗口。

### 4.2 加密

- 加密套件：AES-256-GCM，`sessionKey` 32 位元組。
- Nonce：12 位元組 = 4 位元組大端 `seq` + 8 個零位元組。
- AAD：幀頭前 **8** 位元組，即 `version || type || cipherId(2) || seq(4)`；length 不參與認證。
- 明文：`ClientMessage` 或 `ServerMessage` 的 JSON。
- 接收端驗證解碼後訊息的幀類型與幀頭類型一致。

### 4.3 幀類型

| 值 | 類型 | 方向 |
| --- | --- | --- |
| `0x01` | `exec` | 用戶端 → 被控端 |
| `0x02` | `cancel` | 用戶端 → 被控端 |
| `0x03` | `ping` | 用戶端 → 被控端 |
| `0x04` | `pong` | 被控端 → 用戶端 |
| `0x05` | `output` | 被控端 → 用戶端 |
| `0x06` | `done` | 被控端 → 用戶端 |
| `0x07` | `error` | 被控端 → 用戶端 |
| `0x08` | `cwd` | 被控端 → 用戶端（保留，目前不傳送） |
| `0x09` | `handshake` | 雙向，`custom` 使用 |
| `0x0A` | `auth` | 雙向（保留） |

`custom` 訊息復用 `handshake` 幀類型，透過 payload 里的 `customType` 區分業務。

---

## 5. 訊息

所有訊息都是 JSON。二進位欄位預設是 base64 字串。

### 5.1 `ClientMessage`

| 類型 | 欄位 | 說明 |
| --- | --- | --- |
| `exec` | `id`, `cmd`, `timeout` | 舊版路徑，能力 `execCommand`；v2 用戶端使用 `exec-v2`。 |
| `cancel` | `id` | 取消指定指令。 |
| `ping` | `timestamp` | 1970 年以來的秒數。 |
| `custom` | `customType`, `payload`(base64) | `client-auth-v2`、`client-hello`、`exec-v2` 等。 |

### 5.2 `ServerMessage`

| 類型 | 欄位 | 說明 |
| --- | --- | --- |
| `output` | `id`, `stream`(`stdout`/`stderr`), `data`(base64) | 指令運行期間流式輸出。 |
| `done` | `id`, `exit`(int32), `cwd` | 退出碼；`cwd` 目前固定為 `"/"`。 |
| `error` | `id`(可選), `message` | `id == nil` 表示通道級錯誤。 |
| `pong` | `timestamp` | 回顯 ping 時間。 |
| `cwd` | `path` | 保留/舊版，目前不傳送。 |
| `custom` | `customType`, `payload`(base64) | `server-challenge`、`auth-ok`、`auth-error`、`secure-ready`、`server-shutdown`（保留）。 |

---

## 6. `exec-v2`

`exec-v2` 是 `customType = "exec-v2"` 的 custom 訊息，payload 為 JSON 對象。

### 6.1 欄位

| 欄位 | 類型 | 必填 | 含義 |
| --- | --- | --- | --- |
| `id` | string | 是 | 指令 ID（UUID），用於路由 output/cancel/done。 |
| `cmd` | string | 是 | 要執行的指令；`sudo` 時是用戶端拼好的 root 腳本。 |
| `kind` | string | 是 | `command`、`sudo`、`workflow`、`alias`、`history`、`file`。 |
| `timeout` | number | 是 | 請求超時（秒），被控端會夾到自己的上限。 |
| `validationCommand` | string? | 否 | 當 `cmd` 是包裝指令時，用於策略驗證的原始使用者指令。 |
| `action` | string? | 否 | `alias`/`history`/`file` 的動作。 |
| `name` | string? | 否 | 工作流名、別名名或檔案路徑。 |
| `value` | string? | 否 | 別名展開內容或檔案內容。 |
| `query` | string? | 否 | 歷史搜索詞。 |
| `limit` | number? | 否 | 歷史傳回條數。 |
| `resolve` | bool? | 否 | 為 true 時，被控端用自己的工作流/別名展開 `command`。 |
| `usePTY` | bool? | 否 | 在被控端用偽終端執行指令。省略時沿用被控端自己的 PTY 模式設定。 |

### 6.2 `command`

預設類型。

1. 如果 `resolve == true`，被控端先用自己的 `workflows.yml` 匹配指令第一個 token 對應的工作流。
   - 命中：能力 `runWorkflow`，驗證呼叫和工作流內容，執行工作流內容。
2. 否則被控端用自己的 `AliasStore` 展開別名。
   - 能力 `execCommand`
   - 驗證原始指令和展開後的指令（含違禁詞）。
3. 使用被控端的 shell、工作目錄和自定義 PATH 執行。

控制端不得為遠端指令展開本機的別名/工作流。

選擇 PTY 執行時（`usePTY: true`，或省略且被控端開啟了 PTY 模式），被控端透過偽終端執行指令，並把終端原始位元組作為 `output` 串流傳回。`timeout` 為 `0` 表示互動式指令不設被控端超時。

### 6.3 `sudo`

root 指令由**控制端**拼好，再交給被控端驗證和執行。

用戶端格式（前後綴是協定的一部分，必須完全一致）：

```
/usr/bin/osascript -e 'do shell script "printf %s <base64(command)> | /usr/bin/base64 -D | /bin/zsh -l -s" with administrator privileges'
```

被控端：

1. 從精確的前綴/後綴之間提取 base64；
2. 按 UTF-8 解碼；
3. 對解碼後的真實指令**和** `validationCommand` 同時做 `sudoCommand` 與違禁詞驗證；
4. 用被控端 shell 原樣執行 `cmd`。

格式不匹配時直接拒絕。這樣用戶端不能把違禁指令藏在 base64 里、再用乾淨的 `validationCommand` 繞過檢查。

本機 sudo 密碼永遠不會傳送。

### 6.4 `workflow`

- `name` 指定被控端 `workflows.yml` 里的工作流。
- 能力 `runWorkflow`。
- 被控端驗證工作流內容後執行其指令。
- 目前不插值參數。

### 6.5 `alias`

- `action = list | add | remove`
- `name` = 別名，`value` = 展開內容（`add` 時）
- 能力 `modifyAliases`
- 傳回文本輸出和 `done`。

### 6.6 `history`

- `action = list | search | clear`
- `query`、`limit` 用於 `search`/`list`。
- `list`/`search`：能力 `readHistory`；傳回 JSON 數組：

```json
[
  { "command": "git status", "count": 12, "lastUsed": "2026-12-10T12:34:56Z" }
]
```

- `clear`：能力 `modifyHistory`。

### 6.7 `file`

- `action = read | write | list`
- `name` = 路徑
- `value` = `write` 的內容
- 能力 `fileAccess`
- `read` 上限 8 MiB，超過直接拒絕。
- `write` 使用原子寫入。
- `list` 傳回排序後的檔案名，每行一個。

### 6.8 結果語義

- 指令運行期間透過 `output` 幀流式傳回 stdout/stderr。
- `done(exit)` 結束請求。
- `error(id)` 以錯誤結束請求。
- 被控端單條指令輸出上限：**8 MiB**；超過時傳送截斷標記並殺掉行程組。
- 用戶端輸出上限：**8 MiB**；超過時取消指令。

退出碼：

| 碼 | 含義 |
| --- | --- |
| 行程退出碼 | 正常指令結束 |
| `130` | 被用戶端取消 |
| `124` | 被控端超時 |

取消/超時時被控端傳送 `error(id, message)` 而不是 `done`；用戶端分別映射為 `RemoteExecError.cancelled` 和 `RemoteExecError.timeout`。

### 6.9 PTY 控制

指令以 `usePTY` 運行時，用戶端會在同一條加密連線上傳送額外的 `custom` 訊息：

| `customType` | payload（JSON） | 含義 |
| --- | --- | --- |
| `pty-input` | `{ "id": "<指令 ID>", "data": "<base64 位元組>" }` | 轉發到被控端 PTY 的鍵盤輸入。 |
| `pty-resize` | `{ "id": "<指令 ID>", "cols": 120, "rows": 40 }` | 調整被控端 PTY 大小（`TIOCSWINSZ` + `SIGWINCH`）。 |
| `pty-interactive` | `{ "id": "<指令 ID>" }` | 指令已進入互動模式，取消被控端超時。 |

被控端只接受屬於同一用戶端、且正在運行的 PTY 指令的控制訊息。

---

## 7. 權限與策略

能力（預設全部**拒絕**）：

| 能力 | 授予 |
| --- | --- |
| `execCommand` | 執行普通指令 |
| `runWorkflow` | 解析並執行被控端工作流 |
| `sudoCommand` | 執行控制端拼好的 root 指令 |
| `modifyAliases` | 查看/新增/刪除被控端別名 |
| `readHistory` | 查看/搜索被控端歷史 |
| `modifyHistory` | 清空被控端歷史 |
| `fileAccess` | 讀/寫/列檔案 |

策略檔案：`~/Library/Application Support/RunProcess/remote_access.yml`（預覽版為 `RunProcess-Beta`）。

- `allowedCapabilities` 是顯式白名單。
- `blockedWords` 在 shell token 化後匹配：空白和 `; | & ( ) { } \` $` 會切分 token，引號內不切；同時比較路徑 basename。
- 原始指令和展開後的工作流/別名指令都會驗證。
- 能力檢查在**被控端**進行，不在控制端。

---

## 8. 被控端執行環境

遠端執行由被控端掌握。每條指令都會在主 actor 上讀取被控端當前設定：

- `shell.path` → shell 可執行檔案，預設 `/bin/zsh`
- `workingDirectory.default` → 工作目錄
- `paths.customEnabled` + `paths.yml` → 追加 PATH（僅 zsh）
- `remote.maxCommandTimeout` → 被控端最大超時，預設 3600 秒
- `pty.enabled` → 請求未提供 `usePTY` 時的預設值

實際執行：

```
<shell> -l -c "<custom PATH prefix><command>"
```

超時取 `min(請求超時, 被控端最大超時)`；取消會殺掉整個行程組（`SIGTERM`，200 ms 後 `SIGKILL`）。

PTY 執行時，同一條 shell 指令在偽終端中運行，環境包含 `TERM=xterm-256color`、`COLORTERM=truecolor` 和 UTF-8 locale。互動式指令請求 `timeout: 0` 時不設被控端超時。

遠端別名、工作流、歷史都屬於被控端。控制端本機的 `aliases.yml`、`workflows.yml`、`history.yml` 不參與遠端指令。

---

## 9. 審計日誌

被控端把每條遠端指令追加為一行 JSON：

`~/Library/Application Support/RunProcess/remote_audit.jsonl`

欄位：

| 欄位 | 含義 |
| --- | --- |
| `id` | 審計條目 UUID |
| `date` | ISO-8601 時間 |
| `clientId` | 已配對用戶端 ID |
| `deviceName` | 用戶端顯示名 |
| `ip` | 用戶端 IP |
| `kind` | `command`、`workflow`、`sudo` 等 |
| `command` | 原始/展示指令 |
| `exitCode` | 退出碼 |
| `duration` | 耗時（秒） |
| `cancelled` | 是否取消 |
| `truncated` | 輸出是否被截斷 |

檔案超過 2 MiB 時會保留最近一半。

---

## 10. 錯誤映射

| 情況 | HTTP / 線上訊息 | 用戶端結果 |
| --- | --- | --- |
| 配對 proof 錯誤 | HTTP 401 | 配對失敗 |
| 配對碼鎖定/限速 | HTTP 429 | 配對失敗 |
| 協定版本不匹配 | `authVersion != 2`，或等不到 `auth-ok` | `error.remote.version.mismatch` / 超時 |
| 未知用戶端 / proof 錯誤 | `auth-error` | `error.remote.auth.failed` |
| 能力被拒 | `error(id, reason)` | `RemoteExecError.server` |
| 違禁詞 | `error(id, reason)` | `RemoteExecError.server` |
| 非零退出 | `done(exit != 0)` | `RemoteExecError.commandFailed` |
| 取消 | `error(id, cancelled)` | `RemoteExecError.cancelled` |
| 超時 | `error(id, timeout)` | `RemoteExecError.timeout` |
| 連線斷開 | transport error | `RemoteExecError.connection`；在途請求失敗 |
| 輸出超限 | 截斷標記 + 殺行程 | 錯誤 / 截斷輸出 |

---

## 11. 版本與遷移

- 當前 `authVersion` 和協定版本：**2**。
- 不接受 v1 配對，沒有降級路徑。
- Bonjour TXT 和 `server-challenge` 都會聲明版本 2。
- 跨協定升級後，兩端都要更新，並重新配對。
- 用戶端按被控端穩定 `serverId` 儲存 token，因此換 IP/連接埠不會遺失配對。
- 被控端把 `serverId` 持久化在 `UserDefaults`，配對和 challenge 都會帶上。
- `usePTY` 是選用欄位：舊用戶端不傳送，舊被控端會忽略，仍走管道執行路徑。

---

## 12. 安全邊界

協定面向**可信區域網路**，不適合直接暴露到公網。

- `ws://` 是明文 TCP；payload 由 AES-GCM 加密，但觀察者仍能看到連線元資料和明文 challenge/認證交換。
- 配對 proof 由 **6 位**配對碼派生。抓到一次配對交換的攻擊者可以離線爆破。被控端會限速和鎖定配對碼，但離線嘗試不受被控端控制。建議在可信網路里配對。
- 配對回應里的 token 已加密，`authKey`/`token` 不會明文上網。
- 被控端把 `authKey` 存 Keychain；用戶端把 `token` 存 Keychain。
- 刪除已配對用戶端會刪除其 `authKey`、斷開活躍通道並殺掉運行中的指令。
- 關閉「允許遠端控制」會取消監聽、斷開活躍通道、清理待綁定工作階段並殺掉運行中的指令。
- 待綁定安全工作階段一次性、綁定 IP、300 秒過期。
- 第一條加密幀只用於綁定；待綁定工作階段刪除後，重放首幀不能再次建鏈。
- root 指令仍受 `sudoCommand` 限制；被控端會解碼 base64 並驗證真實指令。
- 兩端都有輸出上限，限制記憶體/網路濫用。
- App **沒有**使用 TLS（`wss://`）。如果需要對區域網路觀察者提供傳輸層保護，請在可信網路使用，或在 `RemoteLinkKit` 里加 TLS 層。

---

## 13. 實現位置

| 區域 | 檔案 |
| --- | --- |
| 配對 v2 模型、認證金鑰、加密回應 | `RunProcess/Models/RemotePairingV2.swift` |
| 被控端監聽、配對 HTTP、認證、exec 分發 | `RunProcess/Services/RemoteServerManager.swift` |
| 用戶端常駐通道、多路復用、流式輸出、取消 | `RunProcess/Services/RemoteClient.swift` |
| 連線建立與 challenge/認證 | `RunProcess/Services/RemoteConnectionManager.swift` |
| `exec-v2` schema | `RunProcess/Models/RemoteExecPayload.swift` |
| 能力、違禁詞 | `RunProcess/Models/RemoteAccessPolicy.swift` |
| root 指令拼接/解析 | `RunProcess/Utils/RemoteCommandComposer.swift` |
| 被控端執行環境 | `RunProcess/Services/RemoteExecutionEnvironment.swift` |
| 審計日誌 | `RunProcess/Services/RemoteAuditLog.swift` |
| 幀/加密/通道 | `RemoteLinkKit` 包：`Frame`、`FrameCodec`、`AESGCMCipher`、`SecureChannel` |

---

## 14. 測試策略

- 純單元測試覆蓋金鑰派生、HMAC proof、配對回應加密、root 指令往返、payload 兼容和舊 host YAML。
- `RunProcessTests/RemoteIntegrationTests.swift` 會在隨機高位連接埠起真實被控端，跑完整的配對/認證/執行連線。它預設跳過，需顯式開啓：

```bash
RUN_REMOTE_INTEGRATION_TESTS=1 xcodebuild test ...
```

或在測試 scheme 的環境變量里設定 `RUN_REMOTE_INTEGRATION_TESTS=1`。

預設跳過是為了避免和正在運行的 App 搶固定連接埠。

---

## 15. 時序概覽

```
用戶端                                      被控端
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
  |-- 加密 client-hello (seq 0) -------------->|  綁定待認證工作階段
  |<------------- 加密 secure-ready -----------|
  |                                            |
  |-- 加密 exec-v2 {id,cmd,...} -------------->|
  |<------------- 加密 output 幀 --------------|
  |<------------- 加密 done/error -------------|
```
