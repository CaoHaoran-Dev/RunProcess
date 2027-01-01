<div align="center">

<img src="../../Images/AppIcon.png" width="112" alt="RunProcess 應用程式圖示">

<h1>RunProcess</h1>

<p><strong>macOS 上的 Spotlight 風格指令啟動器。</strong><br>
一個快速鍵，真實 shell，輸出清晰可讀。</p>

<p>
  <a href="#系統需求"><img src="https://img.shields.io/badge/macOS-13.0%2B-1c1c1e?style=flat-square&logo=apple&logoColor=white" alt="macOS 13+"></a>
  <a href="#技術棧"><img src="https://img.shields.io/badge/SwiftUI-native-F05138?style=flat-square&logo=swift&logoColor=white" alt="SwiftUI"></a>
  <a href="Releases-Notes/Stable/Release-Notes-3.7.1.zh-Hant.md"><img src="https://img.shields.io/badge/release-3.7.1-0A84FF?style=flat-square" alt="Release 3.7.1"></a>
  <a href="../../LICENSE.md"><img src="https://img.shields.io/badge/license-MIT-2EA44F?style=flat-square" alt="MIT License"></a>
</p>

<p>
  <a href="#安裝"><strong>下載</strong></a> ·
  <a href="#功能">功能</a> ·
  <a href="#快速鍵">快速鍵</a> ·
  <a href="#遠端-mac">遠端 Mac</a> ·
  <a href="#從原始碼建置">從原始碼建置</a>
</p>

<p><a href="../../README.md">English</a> · <a href="../zh-Hans/README.zh-Hans.md">简体中文</a> · 繁體中文</p>

</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../../Images/RunProcessDemo-Dark.png">
    <img src="../../Images/RunProcessDemo-Light.png" alt="RunProcess 執行 fastfetch" width="100%">
  </picture>
</p>

RunProcess 是一款輕量的 macOS 指令啟動器，靈感來自 Windows 的「執行」對話框，但背後是真正的 shell。用一個快速鍵叫出它，輸入指令，直接看結果——支援 ANSI 色彩、Tab 補全、歷史、別名、sudo 和遠端 Mac。

> [!NOTE]
> **3.7.1 新內容** — 主題預設集庫與 `.rtp` 主題套件、開發與除錯視窗、SF Symbols 輸出提示、極簡模式終端機，以及視窗關閉和主題相關修正。[查看發行說明 →](Releases-Notes/Stable/Release-Notes-3.7.1.zh-Hant.md)

## 安裝

### 下載

| 通道 | 說明 | 下載 |
| :--- | :--- | :--- |
| **正式版** | 目前發行版本（3.7.1） | [RunProcess.zip](https://downloads.caohaoran.dpdns.org/downloads/runprocess/RunProcess.zip) |
| **預覽版** | 獨立資料目錄與更新來源的測試通道；可能不穩定 | [RunProcess-Preview.zip](https://downloads.caohaoran.dpdns.org/downloads/runprocess/RunProcess-Preview.zip) |

1. 下載並解壓縮。
2. 將 `RunProcess.app` 移至 `/Applications`。
3. 啟動應用程式，按下 `⌘⌥R`。

> [!WARNING]
> RunProcess 未經 Apple 公證。如果首次啟動被 macOS 阻擋，請開啟 **系統設定 → 隱私權與安全性**，點擊 **仍要開啟**。

預覽版將資料存放在 `~/Library/Application Support/RunProcess-Beta/`，並使用獨立的更新來源，可與正式版並存。[了解預覽版 →](About-Preview-Version.zh-Hant.md)

### Homebrew

```bash
brew tap CaoHaoran-Dev/apptap
brew trust CaoHaoran-Dev/apptap
brew install runprocess
```

> 這個 tap 裡的 cask 可能落後於上方的下載包。執行 `brew info runprocess` 查看實際會安裝的版本。

### 系統需求

- macOS 13.0 或以上版本
- Apple Silicon 或 Intel

## 功能

| 能力 | 你能得到 |
| :--- | :--- |
| **直接執行** | 任意 shell 指令，即時輸出；完整 ANSI（8/16/256 色與 24 位元真彩色）、Tab 補全、多行輸入、拖放檔案路徑、YAML 工作流，以及可執行 vim、nano、htop、less 等程式的內建 PTY 終端機。 |
| **快速找回** | 依 frecency 排序的歷史（`↑` / `↓`）、`⌘H` 模糊搜尋、別名（可設定執行時保留不展開）、指令建議、自訂執行檔路徑。 |
| **原生體驗** | 經典或極簡視窗、無 / 毛玻璃 / 液態玻璃、含 `.rtp` 主題套件的縮圖主題預設集庫、緊湊的 Spotlight 風格面板、多視窗（各自獨立工作階段）、失焦自動隱藏、內建輔助說明。 |
| **保持掌控** | sudo 密碼只存在記憶體；可選「永遠以 root 身分執行」、常駐工作階段 shell、自訂 shell 與工作目錄、可讀的錯誤解釋。 |
| **遠端 Mac** | 配對另一台 Mac，每台主機一條加密串流連線；遠端指令可在被控端 PTY 中執行並同步輸入與視窗縮放，被控端掌握 shell/PATH/逾時，並依能力逐項授權、支援禁用詞和稽核日誌。 |
| **照你的習慣來** | App Intents 串接快捷指令和 Siri；自訂 `❯_` 選單列圖示；八種介面語言；以及用於調整執行限制、查看記錄和管理主題的「開發與除錯」視窗。 |

## 使用

點擊選單列的 `❯_` 圖示（或按 `⌘⌥R`），輸入指令，按下 `Enter`。

| 試試這個 | 會發生什麼 |
| :--- | :--- |
| `ls ~/Downloads` | 列出檔案 |
| `open .` | 在 Finder 中開啟目前目錄 |
| `git status` | 顯示 Git 狀態（帶色彩） |
| `/System/Applications/Calculator.app` | 啟動計算機，`open` 前綴會自動加上 |

> [!TIP]
> 從 Finder 拖入檔案會自動插入轉義後的路徑。`Tab` 開啟補全彈出視窗，`↑` / `↓` 瀏覽歷史，`⇧Enter` 換行。

## 快速鍵

| 動作 | 按鍵 | 動作 | 按鍵 |
| :--- | :--- | :--- | :--- |
| 顯示 / 隱藏視窗 | `⌘⌥R` | 執行 | `Enter` |
| 新增視窗 | `⌘N` | 換行 | `⇧Enter` |
| 隱藏視窗 | `⌘W` | 補全 | `Tab` |
| 開啟設定 | `⌘,` | 歷史 | `↑` / `↓` |
| 開啟輔助說明 | `⌘/` | 歷史搜尋 | `⌘H` |
| 強制 PTY / 終端機輸入 | `⌘I` | | |
| 檢查更新 | `⌘U` | 重新執行上一條 | `⌘R` |
| 結束 | `⌘Q` | | |

`⌘⌥R` 可在 **設定 → 一般** 中自訂。

## 介面

### 介面模式

在 **設定 → 外觀 → 介面模式** 中：

| 模式 | 外觀 | 適合 |
| :--- | :--- | :--- |
| **經典** | 標準視窗，包含輸入框、sudo 開關和輸出區 | 長輸出和仔細檢視 |
| **極簡** | 類似 Spotlight 的單行輸入，只有輸出時才展開 | 快速執行單一指令 |

修改後只對新開啟的視窗生效。

### 外觀與個人化

**設定 → 外觀** 分為「介面、主題、視窗、文字、終端配色、版面」六組。

| 設定 | 作用 |
| :--- | :--- |
| 視窗材質 | 純色、毛玻璃（`NSVisualEffectView`）或液態玻璃（macOS 26+） |
| 強調色 | 跟隨系統強調色，或從預設 / 自訂中選擇 |
| 背景圖片 | 可選的視窗背景圖片，可調不透明度 |
| 文字 | 輸入、輸出、終端分別設定字體、字級與顏色 |
| 終端配色 | ANSI 16 色的淺色、深色調色盤，附編輯器 |
| 版面 | 寬鬆、標準、緊湊，或自訂內容內邊距 |
| 主題預設集 | 縮圖主題庫；儲存、重新命名、刪除、匯入、匯出、重新載入、恢復預設主題 |

主題儲存在 `~/Library/Application Support/RunProcess/Preferences/theme.yml`，Beta / Debug 建置使用各自的資料目錄。使用者儲存與匯入的預設集以資料夾形式放在 `Preferences/Themes/`，每個資料夾包含 YAML、背景圖片和可選的 `info.yml` 屬性。目前主題直接參照預設集資料夾裡的 `Backgrounds/` 圖片，不再額外複製；只有未儲存主題自己的背景圖片放在 `Preferences/Current/Backgrounds/`。外觀頁頂部顯示目前主題的預覽和名稱，下方以縮圖列出其他預設集；縮圖依目前 macOS 版本和淺色 / 深色外觀繪製真實視窗與系統桌布。按一下縮圖即可套用。在目前主題預覽旁的「更多」選單中可將目前外觀儲存為具名主題、匯入 `.rtp` 主題套件或 YAML 主題，或匯出為 `.rtp`（RunProcess Theme Package）壓縮檔；匯出進階選項可以選擇附加 `info.yml`，填寫作者、版本、描述、首頁、授權條款等說明資訊。在主題上按右鍵可以檢視或編輯屬性、匯出，以及重新命名或刪除已儲存的預設集；內建預設主題不可重新命名或刪除。頁面底部的「恢復預設主題…」只重設主題。macOS 15 及更早版本預設毛玻璃，macOS 26 及以上版本預設液態玻璃；不支援的系統會隱藏液態玻璃選項。外觀套用到主視窗、建議面板和「關於」視窗；設定與輔助說明沿用系統外觀。

### 視窗行為

RunProcess 是選單列應用程式：隱藏 Dock 圖示，主視窗是緊湊的 Spotlight 風格面板，會隨輸出內容展開。預設失焦後自動隱藏所有視窗，與 Spotlight 一致，可在 **設定 → 一般** 中關閉。

### 輔助說明

按下 `⌘/` 或從選單列選擇 **RunProcess 輔助說明**。輔助說明視窗有側邊欄，涵蓋總覽、鍵盤快速鍵、指令技巧、工作階段模式、PTY 模式、以 root 身分執行、別名、外觀和遠端執行。外觀主題裡介紹了主題預設集、視窗材質、文字設定、終端配色和版面密度。

## 開發與除錯

在選單列開啟 **設定** 時按住 **Option**，選單項目會變成 **開發與除錯…**；點按即可開啟。

| 分區 | 作用 |
| :--- | :--- |
| **概覽** | 建置與執行環境資訊；複製診斷報告；在 Finder 中顯示資料目錄。 |
| **執行** | 調整本機指令逾時時間（5–300 秒）和最大輸出大小（1–50 MB），或恢復預設值。輸出上限適用於本機指令、PTY 輸出和常駐 Shell 工作階段；互動式 PTY 工作階段和遠端指令不受逾時限制。 |
| **底層設定** | 設定 PTY 初始欄數與列數、WebSocket 連接埠、配對 HTTP 連接埠、心跳間隔與逾時、遠端輸出與檔案傳輸上限；也可以編輯原始偏好設定（JSON）和資料檔案（YAML），儲存需要 macOS 授權。連接埠修改會在重新啟動遠端服務後生效。 |
| **除錯工具** | 從磁碟重新載入主題；檢視並重新啟動遠端服務；啟用、在 Finder 中顯示或清空遠端除錯記錄；開啟指令預處理、補全候選、輸出描繪或錯誤解釋的階段追蹤。追蹤只記錄各階段的詮釋資料，不記錄指令正文、路徑或輸出內容。 |
| **儲存與記錄** | 顯示應用程式資料、主題和記錄的位置，每一項都可以在 Finder 中顯示。 |
| **高風險操作** | 清除指令歷史、指令別名、工作流程、自訂路徑、目前主題、遠端主機或已配對用戶端，以及重設所有設定。每項操作都需要輸入密碼通過 macOS 授權。 |

部分變更需重新啟動應用程式後生效。原始設定編輯器和破壞性操作都受系統授權提示保護。

## Shell 與執行

### Shell

在 **設定 → 一般 → Shell** 中選擇執行指令所用的 Shell。RunProcess 支援自訂 Shell，例如 `bash`、`fish`，但 **工作階段模式** 和 **自訂 PATH 注入** 需要 `zsh`。

### 工作階段模式

在 **設定 → 工作階段** 中啟用。只影響新開啟的視窗。

工作階段模式下，每個視窗持有一個長駐 `zsh` 行程，`cd`、`export` 等指令會在同一視窗的後續指令中生效，行為更接近真實終端機。

視窗標題會顯示為 `RunProcess - 工作階段 — <目前目錄>`。

| 行為 | 非工作階段 | 工作階段 |
| :--- | :--- | :--- |
| 執行 `cd` 後 | 仍停留在預設工作目錄 | 切換至新目錄 |
| 執行 `export` 後 | 環境變數遺失 | 保留環境變數 |
| 啟動額外開銷 | 每個指令開啟新 shell | 重複使用單一 shell |
| 隔離性 | 完全隔離 | 工作階段內共享狀態 |

### PTY 模式

在 **設定 → 工作階段 → PTY 模式** 中開啟後，指令會在偽終端（PTY）中執行，vim、nano、htop、less 等需要真實 TTY 的互動式程式可以在 RunProcess 中執行。工作階段模式的視窗以及背景和捷徑執行也會使用 PTY。

PTY 輸出會顯示在內建終端機視圖中，支援鍵盤和輸入法、貼上以及視窗縮放。未被識別為互動式的指令在開始使用終端機控制序列時也會自動切換到終端機。按 `⌘I` 可以強制目前指令走 PTY；終端機啟用時用於在終端機和輸入框之間切換焦點。

在極簡介面模式下，互動式終端機以緊湊的玻璃卡片顯示：頂部是輸入列，下面依序是終端機提示列和終端機內容。

遠端指令也可以使用被控端的 PTY。開啟 PTY 模式或按 `⌘I` 後，終端機尺寸、鍵盤輸入和視窗縮放會透過加密連線同步。

### Sudo

勾選「以 root 身分執行」後執行指令，會跳出密碼提示。

每次執行 sudo 指令都需要重新輸入密碼。密碼僅在執行期間存於記憶體，不會被儲存或記錄。

在 **設定 → Sudo** 中開啟 **永遠以 root 身分執行**，主視窗的 sudo 開關會鎖定為開且不可改，圖示變成實心鎖。每次執行仍會跳出密碼提示。

### 路徑

**設定 → 路徑** 面板有兩個部分。

**預設工作目錄** 設定新視窗的工作目錄。未設定時使用使用者主目錄；如果設定的路徑不存在，會自動退回主目錄，並在設定面板中顯示警告。

**自訂路徑** 新增資料夾，裡面的命令列工具和 `.app` 可以直接用名稱執行。

| 輸入 | 執行 |
| :--- | :--- |
| `myscript`（位於此處新增的 `~/bin` 中） | `~/bin/myscript` |
| `fastfetch`（透過 Homebrew 安裝） | `/opt/homebrew/bin/fastfetch` |
| `Safari`（於此處新增 `/Applications`） | `/Applications/Safari.app` |

這裡的資料夾會被 **附加到 PATH**，所以系統 PATH 和你在設定檔裡設定的 PATH 都會保留。命令列工具由 Shell 自己按 PATH 解析。`.app` 會以不區分大小寫的方式比對，並透過 `open` 啟動。

自訂路徑存放在 `~/Library/Application Support/RunProcess/paths.yml`：

```yml
paths:
  - /Applications
  - ~/bin
  - /opt/homebrew/bin
```

變更立即生效。自訂 PATH 注入需要 `zsh`。

### 別名

別名讓你為常用指令定義短名稱。在補全彈出視窗裡，別名排在歷史和指令建議前面，工作流則排在最前。

| 別名 | 展開為 |
| :--- | :--- |
| `gs` | `git status` |
| `gp` | `git pull --rebase` |
| `ll` | `ls -lah` |
| `serve` | `python3 -m http.server 8000` |

自訂別名存放在 `~/Library/Application Support/RunProcess/aliases.yml`：

```yml
aliases:
  - name: gs
    expansion: git status
  - name: serve
    expansion: python3 -m http.server 8000
    keepAliasOnExecute: true
```

別名預設會在執行時展開。設定 `keepAliasOnExecute: true`（或在別名編輯器中開啟「執行時顯示不展開」）後，輸入框和歷史會保留別名，但仍執行展開後的指令。

手動編輯檔案後請重新啟動應用程式；在 **設定 → 別名** 裡做的變更會立即生效。

### 指令歷史

你在視窗裡執行的每條指令都會被記錄。歷史支援兩個功能：

- **`↑` / `↓` 瀏覽** —— 依 frecency 排序：經常使用、最近用過的排前面
- **`⌘H` 搜尋** —— 全量模糊比對（`gst` 能符合 `git status`）

歷史存放在 `~/Library/Application Support/RunProcess/history.yml`（預覽版使用 `RunProcess-Beta`）。最多 500 筆，超出時先淘汰最久未用的。可以在選單列點 **清除指令歷史** 清空全部。

### 工作流

在 **設定 → 工作流** 中儲存多行腳本，然後在輸入框裡輸入工作流名稱即可執行。它們存放在 `~/Library/Application Support/RunProcess/workflows.yml`：

```yml
workflows:
  - name: deploy
    description: Deploy to production
    commands: |
      git pull
      npm run build
```

## 遠端 Mac

RunProcess 可以操作另一台開啟了 **設定 → 遠端 → 允許遠端控制** 的 Mac。

| 角色 | 負責 |
| :--- | :--- |
| **被控端** | 掌握能力（指令、工作流、root、別名、歷史、檔案）、禁用詞、最大逾時、已配對用戶端和稽核日誌。指令使用被控端自己的 shell、工作目錄和 PATH；root 指令仍需要被控端的「以 root 身分執行」權限。 |
| **控制端** | 在 **設定 → 遠端 → 新增主機** 裡配對一次，然後在選單列的「遠端」子選單裡選擇主機。配對過程加密，並使用挑戰回應認證；token 存在 Keychain。 |
| **連線** | 每台主機一條常駐加密連線，帶心跳、串流輸出、取消和逾時；取消或逾時會終止整個遠端行程群組。 |

配對分三步：

1. 在被控端開啟 **允許遠端控制**，並授予需要的能力。
2. 在控制端開啟 **設定 → 遠端 → 新增主機**，填入位址、連接埠和 6 位配對碼。
3. 在選單列的「遠端」子選單裡選擇主機。

> [!IMPORTANT]
> 3.7.1 使用 v2 協定。使用遠端 PTY 需要兩台 Mac 都更新；現有 v2 配對繼續有效。舊版被控端會忽略 PTY 請求並繼續走管道執行路徑；v1 配對會被拒絕，不會降級。

協定細節見 [遠端協定 v2](Remote-Protocol.zh-Hant.md)。

## 快捷指令 (App Intents)

RunProcess 接入了 macOS 快捷指令和 Siri，你可以使用以下動作：

- **執行指令** —— 在背景下執行指令並傳回輸出
- **搜尋指令歷史** —— 尋找以前執行過的指令
- **新增別名** —— 透過快捷指令自動建立別名
- **清除指令歷史** —— 清空所有紀錄
- **執行遠端指令** —— 在已配對的 Mac 上執行指令
- **搜尋遠端歷史** —— 搜尋已配對 Mac 的指令歷史

## 更新

RunProcess 使用 [Sparkle](https://sparkle-project.org) 提供更新。

- **檢查更新** —— 選單列，或按 `⌘U`
- **自動檢查** —— 每天一次，在 **設定 → 更新** 中切換
- **自動下載** —— 在 **設定 → 更新** 中切換；安裝仍需確認

更新套件經過密碼學簽章，安裝前會驗證。

## 資料檔案

RunProcess 將使用者資料儲存於 `~/Library/Application Support/RunProcess/`（預覽版使用 `RunProcess-Beta`，Debug 建置使用 `RunProcess-Debug`）：

```
├── aliases.yml         # 指令別名
├── history.yml         # 指令歷史（最多 500 筆）
├── paths.yml           # 自訂執行檔搜尋路徑
├── workflows.yml       # 多行工作流
├── remote_hosts.yml    # 本機可以控制的遠端主機
├── paired_clients.yml  # 允許控制本機的裝置
├── remote_access.yml   # 遠端權限和禁用詞
└── remote_audit.jsonl  # 遠端執行稽核日誌
```

較舊的 JSON 檔案（`aliases.json`、`history.json`）首次啟動會自動移轉。

## 更多執行方式

### 每夜建置

預覽版也會由 [Night Build 工作流](https://github.com/CaoHaoran-Dev/RunProcess/actions/workflows/nightly.yml) 打包：北京時間每晚 22:00 定時觸發，也可手動執行。每次執行會把 `RunProcess-Preview.YYYY.MM.DD.zip`（日期取北京時間）上傳到該次執行的 **Artifacts**，下載需登入 GitHub。

### 線上體驗

造訪 GitHub Pages：[Process WebHub](https://CaoHaoran-Dev.github.io/Process-WebHub/runprocess)。

## 語言

RunProcess 支援英文、簡體中文、繁體中文、日文、韓文、法文、德文和西班牙文。若要僅針對 RunProcess 使用不同語言，請前往 **系統設定 → 一般 → 語言與地區 → 應用程式** 並選擇 RunProcess。此功能需要 macOS 13 或以上版本。

## 從原始碼建置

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

產物在 `build/Build/Products/Release/RunProcess.app`。把 `-scheme RunProcess` 換成 `-scheme "RunProcess Preview"` 可以建置預覽版，產物在 `build/Build/Products/Release/RunProcess Preview.app`。需要 Xcode 16.0 或以上版本。

## 技術棧

| 層 | 使用 |
| :--- | :--- |
| 語言與介面 | Swift、SwiftUI |
| 更新 | [Sparkle](https://sparkle-project.org) |
| 全域快速鍵 | [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) |
| 遠端連線 | RemoteLinkKit（Swift Package） |
| 設定 | YAML（[Yams](https://github.com/jpsim/Yams)） |

## 貢獻

歡迎提交 PR 或回報問題！開發環境、程式碼風格和 PR 規範請先閱讀 [貢獻指南](CONTRIBUTING.zh-Hant.md)。

安全性問題：請不要開公開 issue，請透過 [GitHub Security Advisories](https://github.com/CaoHaoran-Dev/RunProcess/security/advisories/new) 私密回報，詳見 [SECURITY.zh-Hant.md](SECURITY.zh-Hant.md)。

本專案基於 [MIT License](../../LICENSE.md) 開源。

<div align="center">
  <sub>MIT © 2026 <a href="https://github.com/CaoHaoran-Dev">CaoHaoran-Dev</a></sub>
</div>
