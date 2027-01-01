# 開發文件

> [English](../../DEVELOPMENT.md) · [简体中文](../zh-Hans/DEVELOPMENT.zh-Hans.md) · 繁體中文

本文件介紹程式碼結構、建置與測試、程式碼慣例和發佈步驟。貢獻流程與專案範圍見 [CONTRIBUTING.zh-Hant.md](CONTRIBUTING.zh-Hant.md)，遠端協定的傳輸格式見 [Remote Protocol v2](Remote-Protocol.zh-Hant.md)。

## 目錄結構

```
RunProcess/
├── App/          應用程式入口、工作階段、App Intents
├── ViewModels/   CommandViewModel（輸入、輸出、補全、記錄、錯誤）
├── Views/        ContentView、RunTextField、OutputTextView、Settings、Help
├── Models/       記錄、別名、工作流程、路徑、遠端主機/配對/策略
├── Plugins/      預留的外掛契約與識別碼（尚無執行環境）
├── Services/     執行器、持久 shell、遠端伺服器/用戶端
├── Utils/        AppSettings、ANSIParser、ShellQuoting、Keychain 等
└── Resources/    在地化與資源
RunProcessTests/  單元測試與遠端協定測試
Docs/             協定文件、發佈說明、翻譯
PluginAPI/        TypeScript 外掛 API 宣告（預留，尚無執行環境）
```

## 架構

### 應用程式生命週期與視窗

`RunProcessApp` 擁有 `MenuBarExtra`、設定/輔助說明場景和 `AppDelegate`。應用程式以選單列附件（`.accessory`）執行並註冊全域快速鍵；本機按鍵監聽器處理 `⌘W/⌘N/⌘,/⌘H/⌘R/⌘//⌘U/⌘Q`。`AppDelegate` 還負責 Bonjour 探索、Sparkle 更新、遠端配對碼通知，以及在開啟遠端控制時啟動 `RemoteServerManager`。

每個視窗是一個 `Session`，各自持有 `CommandViewModel`、`SudoAuthManager`、可選的 `PersistentShell` 和目前程序處理常式。`SessionManager` 強參考存活的 Session。注意不要在視窗、view model 和補全面板之間造出循環參考。

### 指令執行

`CommandViewModel.executeCommand` 先對本機指令做前處理（`.app` 路徑、自訂路徑、工作流程、別名），記錄歷史，再經 `Session.execute` 路由：

- **遠端主機**（視窗已綁定主機）→ 透過加密連線交給 `RemoteExecutor`；開啟 PTY 模式或按 `⌘I` 時請求被控端在偽終端中執行
- **強制 PTY**（`⌘I`）或開啟 **PTY 模式** → 本機路徑使用 `PTYCommandRunner`，在偽終端中執行指令
- **sudo** → `SudoAuthManager`（密碼只在記憶體中使用）
- **工作階段模式**（zsh）→ `PersistentShell`
- **預設** → 用選取的 shell 啟動 `Process`，注入自訂 PATH、處理逾時並終止整個程序群組

未開啟 PTY 模式且未強制 PTY 時，前景互動式指令仍會以 `error.interactive.command` 拒絕。取消邏輯也依相同路由分派，包括取消正在執行的 PTY 執行。`CommandExecutor` 是背景與 App Intents 使用的共用執行服務，支援按次獨立取消。`ANSIParser` 負責顏色渲染，`ErrorClassifier` 解釋常見錯誤，`CommandPreprocessor` 判定互動式指令。

### PTY 與互動式終端機

PTY 模式在設定 → Session 中獨立設定。本機指令透過 `PTYCommandRunner` 在偽終端中執行；工作階段模式下常駐 zsh 本身也可以執行在 PTY 中。遠端指令同樣可以使用 PTY：`RemoteExecutor` 在 `exec-v2` 請求裡傳送 `usePTY`，被控端透過 `PTYCommandRunner` 執行，`RemoteClient` 透過加密連線上的 `pty-input` / `pty-resize` custom 訊息轉發終端輸入和視窗縮放。`TerminalInteractionDetector` 監聽輸出中的非 SGR 終端控制序列，在執行時把未列入白名單的 TUI/CLI 工具切換到互動式終端機。`TerminalEmulator` 維護 VT100/xterm 畫面（備用畫面、捲動區、寬字元、UTF-8 分塊、256/truecolor、DEC 圖形），`TerminalView` 負責鍵盤/輸入法、貼上和視窗縮放（`TIOCSWINSZ` + `SIGWINCH`）。`⌘I` 可強制目前指令走 PTY，終端機啟用時用於在終端機和 RunProcess 輸入框之間切換焦點。

### 遠端控制

主機端位於 `Services/RemoteServerManager.swift`：監聽 52731 的 WebSocket 與 52732 的 HTTP 配對端點，透過 Bonjour `_runprocess._tcp` 廣播，執行能力開關、違禁詞與逾時策略，串流輸出並寫入稽核記錄。配對 v2 在 `Models/RemotePairingV2.swift` 中實作（HKDF 金鑰衍生、HMAC 證明、AES-256-GCM 包裝 token）。用戶端（`RemoteClient`、`RemoteExecutor`、`RemoteConnectionManager`）為每台主機維護一條帶心跳與重連的加密連線。修改任何傳輸格式前請先閱讀 [Remote Protocol v2](Remote-Protocol.zh-Hant.md)。

### 持久化

YAML 儲存使用 Yams，位於應用程式支援目錄（`AppEnvironment.appSupportFolderName`）：正式版是 `RunProcess`，Preview 版是 `RunProcess-Beta`，Debug 建置使用 `RunProcess-Debug`（除錯不會污染正式版使用者資料；Debug 同時使用 `test.` 的 UserDefaults 前綴和 `com.runprocess.remote.debug` 的 Keychain 服務）。`AppSettings` 封裝 `UserDefaults`，Preview 版的鍵帶 `beta.` 前綴。舊 JSON 檔案會自動遷移。

### App Intents

`RunCommandIntent`、`RemoteIntents` 等相關 Intent 向 Shortcuts 與 Siri 提供指令執行、歷史搜尋、別名管理及遠端指令。

### 外掛契約（預留）

`RunProcess/Plugins/PluginContracts.swift` 與 `RunProcess/Plugins/PluginRPC.swift` 是未來 JavaScript/TypeScript 外掛宿主的相容性邊界。`PluginAPI/runprocess-plugin-api.d.ts` 是面向外掛作者的 TypeScript 宣告：契約版本 `2` 定義清單（`plugin.yml`，包含 `entryPoint`、權限與擴充點）、43 項權限、18 個擴充點、23 個宿主服務命名空間（128 個方法）、擴充處理器簽章，以及 JSON-RPC 2.0 請求／回應／通知信封。Swift 側的 `PluginHostMethod` 鏡像宿主方法目錄。宣告與 Swift 程式碼都只是契約：目前不會讀取清單、載入或安裝 JavaScript、呼叫處理器或處理 RPC 請求。`testTypeScriptDeclarationMatchesSwiftCatalog` 用於保持 TypeScript 與 Swift 目錄一致。

外掛儲存依通道預留在 `<Application Support>/<appSupportFolderName>/Plugins`（`DeveloperPaths.pluginsDirectory`），僅在未來的外掛功能需要時才建立目錄。開發與除錯介面及診斷報告目前刻意不顯示外掛契約；在執行環境實作前不應出現外掛相關頁面或狀態項目。同一契約版本內須保持現有識別碼穩定；修改清單結構、權限識別碼、宿主方法名稱或擴充點識別碼前，先遞增 `PluginArchitecture.contractVersion`。TypeScript 外掛將編譯為 JavaScript 並透過 JSON-RPC 跨越宿主邊界；宿主服務以帶型別命名空間提供，並受清單權限約束。

## 開發環境

要求：

- macOS 14.5 或以上
- Xcode 16.0 或以上
- Swift 5.9+（隨 Xcode 附帶）

CI 在 `macos-26` runner（arm64）上執行，使用映像內建的 Xcode 26。在 Actions 頁面手動執行時可切換到 macOS 27 runner（`xcode-27`）並指定具體 Xcode 版本。Preview/Beta 功能可能需要比最低要求更新的 Xcode；只改正式版時 Xcode 16.0 就夠。

```bash
git clone https://github.com/CaoHaoran-Dev/RunProcess.git
cd RunProcess
open RunProcess.xcodeproj
```

在 Xcode 中選擇 `RunProcess` scheme，按 `⌘B` 建置、`⌘R` 執行。應用程式以選單列附件形式啟動，找 `❯_` 圖示。Debug 建置的資料存於 `RunProcess-Debug/`。開發 Preview/Beta 功能請用 `RunProcess Preview` scheme（帶 `BETA` 標記，資料存於 `RunProcess-Beta/`）。

### 相依套件

透過 Swift Package Manager 管理，首次建置自動解析：

- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) —— 全域快速鍵
- [RemoteLinkKit](https://github.com/CaoHaoran-Dev/RemoteLinkKit) —— 遠端連線與協定
- [Sparkle](https://sparkle-project.org) —— 更新分發
- [Yams](https://github.com/jpsim/Yams) —— YAML 解析

## 測試

兩個測試 Target 分別綁定兩個 scheme。`RemoteConnectionTests` 匯入 `RunProcess_Preview`，只在 Preview scheme 下編譯。

正式版（`RunProcessTests`）：

```bash
xcodebuild test \
  -project RunProcess.xcodeproj \
  -scheme RunProcess \
  -destination "platform=macOS,arch=arm64" \
  CODE_SIGNING_ALLOWED=NO
```

預覽/Beta 版（`RunProcessPreviewTests`）：

```bash
xcodebuild test \
  -project RunProcess.xcodeproj \
  -scheme "RunProcess Preview" \
  -destination "platform=macOS,arch=arm64" \
  CODE_SIGNING_ALLOWED=NO
```

只跑單一測試類別，用 `-only-testing`：

```bash
xcodebuild test \
  -project RunProcess.xcodeproj \
  -scheme RunProcess \
  -destination "platform=macOS,arch=arm64" \
  -only-testing:RunProcessTests/ShellQuotingTests \
  CODE_SIGNING_ALLOWED=NO
```

CI 對每個 PR 用 Release 建置兩個 scheme、用 Debug 執行測試。

## 除錯

- **崩潰記錄**：`~/Library/Logs/DiagnosticReports/` 下以 `RunProcess-` 開頭的檔案
- **遠端記錄**：Console.app 中來自 RunProcess 的記錄；遠端記錄帶有 `[Server]`、`[Remote]`、`[Pair]`、`[Session.execute]` 等標籤
- **遠端除錯檔**：DEBUG 建置寫入 `/tmp/runprocess-remote-debug.log`（`RemoteDebugLog`）
- **開發階段追蹤**：`/tmp/runprocess-developer-trace.log`，在「開發與除錯 → 除錯工具 → 階段追蹤」中依階段開啟；只記錄詮釋資料，不記錄指令正文、路徑或輸出內容
- **編譯旗標**：測試 Target 定義 `RUNPROCESS_TEST`（`AppEnvironment.isTest`）；Preview 定義 `BETA`
- **通知圖示快取**：bundle 內 `AppIcon.icns` 的雜湊變化時，`AppIconCacheRefresher` 會重新登記 App bundle、清除使用者層級 IconServices 索引，並重啟一次 `iconservicesagent` / `NotificationCenter`（雜湊存於 `appIcon.cacheHash.v1`）。Debug 設定也定義了 `RUNPROCESS_TEST`，所以測試環境改用 `XCTestConfigurationFilePath` 判斷

`⌘R` 重跑上一條指令；把檔案拖進輸入框可插入轉義後的路徑。

## 程式碼風格

### 通用

- 跟隨現有風格，不確定時看鄰近程式碼
- 清晰勝過聰明；函式保持小而專注
- 給不明顯的地方加註解，顯而易見的不用加

### Swift

- **行長**：目標 120 字元，硬上限 150
- **命名**：型別用 `UpperCamelCase`，成員用 `lowerCamelCase`
- **存取控制**：預設 `private`，需要時才放寬
- **可選值**：避免強制解包（`!`），除非不變量明顯
- **並行**：跨 actor 使用的資料型別標 `nonisolated`；UI 用 `@MainActor`

### SwiftUI

- 一個檔案一個 view（盡量）
- 抽子 view，別把 `body` 嵌太深
- `@State` 給 view 本機狀態，`@ObservedObject` 給共享 model
- 內容依賴可選資料時，用 `.sheet(item:)` 而不是 `.sheet(isPresented:)`
- 設定頁內容跟隨視窗寬度伸縮，不要加固定最大寬度或固定寬度的控制項；視窗最小寬度是有側欄 620pt、僅詳情 460pt
- 介面觸發的 `ThemeStore` 修改統一走 `AppearancePane` / `ThemePaletteView` 裡的延遲輔助方法——在 SwiftUI 視圖更新期間發布會觸發 “Publishing changes from within view updates” 警告

### 在地化

**所有面向使用者的字串必須在地化。**

- Swift 裡用 `NSLocalizedString("key", comment: "")`
- 所有 key 加入 `RunProcess/Resources/Localizable/*.lproj/Localizable.strings` 下的每個檔案（`en`、`zh-Hans`、`zh-Hant`、`ja`、`ko`、`fr`、`de`、`es`）
- key 按功能分組（如 `settings.aliases.*`）
- `.strings` 檔案存成 **UTF-8 無 BOM**

缺 key **不會**讓建置失敗——執行時應用程式會直接顯示原始 key 字串。提交前請手動檢查所有在地化檔案。

新增語言：在 `RunProcess/Resources/Localizable/` 下建立 `<code>.lproj/Localizable.strings`（用標準 [BCP 47](https://en.wikipedia.org/wiki/IETF_language_tag) 代碼，如 `ja`、`de`、`fr`），複製英文版，只翻譯值，切換系統語言驗證。

### 註解

程式碼裡大部分註解是中文。註解用哪種語言都可以，reviewer 都能看。

## 資料檔案

正式版（`~/Library/Application Support/RunProcess/`）：

```
├── aliases.yml      # 指令別名
├── history.yml      # 指令記錄（最多 500 筆）
└── paths.yml        # 自訂執行檔搜尋路徑
```

預覽/Beta 版（`RunProcess-Beta/`）額外包含：

```
├── workflows.yml         # 多行指令稿
├── remote_hosts.yml      # 本機可控制的遠端主機
├── paired_clients.yml    # 配對到本機的用戶端
├── remote_access.yml     # 能力開關 + 違禁詞
└── remote_audit.jsonl    # 遠端執行稽核記錄
```

### 外觀主題（`Preferences/`）

外觀設定寫入一個主題檔案：

```
Preferences/
├── theme.yml               # 目前主題（視窗、文字、ANSI 配色、版面）
├── .theme-selection        # 顯式選取的預設集 id（用於內容相同的預設集）
├── Themes/<name>/theme.yml # 使用者儲存 / 匯入的預設集
├── Themes/<name>/Backgrounds/<uuid>.<ext> # 預設集背景圖片
├── Themes/<name>/info.yml  # 可選的作者 / 版本 / 描述等屬性
└── Current/Backgrounds/<uuid>.<ext> # 未儲存目前主題的背景圖片
```

`ThemeStore` 負責這個檔案（`RunProcess/Models/ThemeStore.swift`）。首次啟動時遷移舊的 `appearance.style`、`output.colorsEnabled`、`outputColorScheme` 三個值；之後 `theme.yml` 是主題內容的唯一真源。`.theme-selection` 旁車檔案記錄顯式選取的預設集，使內容相同的預設集也能分別選取；檔案缺失或失效時回退到按內容比對。儲存會延遲合併；解析失敗時先備份再回退到預設主題，不靜默覆寫使用者檔案。顏色使用 `#RRGGBB`，非法值回退預設；字級、內邊距越界會被收斂。每個使用者預設集是一個資料夾，包含 `theme.yml`、`Backgrounds/` 下的背景圖片和可選的 `info.yml`。目前主題直接參照預設集資料夾裡的 `Backgrounds/<uuid>.<ext>`，不再複製；只有未儲存主題自己的背景圖片放在 `Current/Backgrounds/`。舊的根 `Preferences/Backgrounds/` 會自動遷移並刪除。匯出會將該資料夾打包為 `.rtp`（RunProcess Theme Package）壓縮檔；匯出進階選項可以選擇在套件內加入 `info.yml`（作者、版本、描述、首頁、授權條款）。舊版平鋪的 `<name>.yml` 預設集會自動遷移，舊版 YAML 匯入仍然支援。

改 schema 時：保持舊資料可讀，用真實的舊檔案測試遷移，不要靜默丟棄使用者資料；新增檔案時同步更新本節。

## 發佈流程（僅維護者）

1. 更新 `Info.plist` 裡的 `CFBundleShortVersionString` 和 `CFBundleVersion`
2. 功能有變就更新 README
3. 提交 `Release vX.Y.Z`
4. 用附註標籤打 `vX.Y.Z` 並推送
5. 在 GitHub 建立 Release：標題 `RunProcess vX.Y.Z`，雙語說明（英文在前，中文在後），附上 `RunProcess.zip`
6. 用 `xcodebuild archive` 打包。有公證憑證則公證；目前公開版本**未**公證，使用者首次開啟需點「仍要開啟」
