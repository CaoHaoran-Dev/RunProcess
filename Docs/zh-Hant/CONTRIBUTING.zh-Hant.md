# 為 RunProcess 貢獻

> [English](../../CONTRIBUTING.md) · [简体中文](../zh-Hans/CONTRIBUTING.zh-Hans.md) · 繁體中文

感謝你願意改進 RunProcess。本文件涵蓋 issue 回報、Pull Request 流程和專案不做什麼。

## 你可以做什麼

- 回報 bug 或提功能建議：開 issue
- 修 bug、加功能、改文件或翻譯：提 Pull Request

## 開始之前

- 先搜[既有的 issue](https://github.com/CaoHaoran-Dev/RunProcess/issues)，大改動先開 issue 討論方向
- 讀一遍 [README](../../README.md) 了解專案定位

**不做的事**（有意不支援）：

- 記錄或別名的雲端同步
- 商業化功能（廣告、訂閱、內購、付費牆）
- 使用者帳號體系或使用追蹤（遙測）

**計劃中，尚未實作**——寫程式碼前請先開 issue 討論設計：

- 外掛系統（目前僅保留契約與唯讀開發診斷，不包含載入、安裝或執行）
- 指令片段
- 長輸出摺疊
- 長指令完成通知

## 回報問題

回報 bug 請寫清：你做了什麼、期望發生什麼、實際發生什麼，以及環境資訊（macOS 版本、RunProcess 版本、晶片、Shell、工作階段模式）。崩潰時附上 `~/Library/Logs/DiagnosticReports/RunProcess-*` 記錄；遠端功能問題附上 Console 中相關的 RunProcess 記錄（遠端記錄帶有 `[Server]`、`[Remote]`、`[Pair]`、`[Session.execute]` 標籤）；敏感路徑請自行打碼。

提功能建議請描述使用情境、你設想的方案，以及考慮過的替代方案。

## 開發環境

程式碼結構、本機建置與測試、程式碼風格、資料格式和發佈步驟見 [DEVELOPMENT.zh-Hant.md](DEVELOPMENT.zh-Hant.md)。

## Pull Request

保持改動小而聚焦。提交前：

- [ ] 無警告建置，兩個 scheme 的測試都通過
- [ ] 新增的使用者可見字串已在地化
- [ ] 若改儲存格式，舊資料可無損遷移
- [ ] 若改遠端協定或策略，在 PR 描述中說明相容性影響

PR 描述請寫清改了什麼、為什麼（關聯 issue）、怎麼測的；UI 改動附截圖，破壞性變更請註明。

提交訊息用簡短的祈使句標題，正文說明原因即可。

維護者會在幾天內 review。請用新 commit 回應意見（review 期間不要 force-push）；通過後由維護者 squash 合併。

## 行為準則與聯絡

保持禮貌，對程式碼不對人，預設善意。安全問題請透過 [GitHub Security Advisories](https://github.com/CaoHaoran-Dev/RunProcess/security/advisories/new) 私密回報（見 [SECURITY.zh-Hant.md](SECURITY.zh-Hant.md)）；一般問題開 [Discussion](https://github.com/CaoHaoran-Dev/RunProcess/discussions)，bug 開 [Issue](https://github.com/CaoHaoran-Dev/RunProcess/issues)。

## 授權條款

提交貢獻即表示同意你的貢獻以 [MIT 授權條款](../../LICENSE.md) 授權。

MIT © 2026 CaoHaoran-Dev
