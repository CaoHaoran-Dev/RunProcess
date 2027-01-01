# 开发文档

> [English](../../DEVELOPMENT.md) · 简体中文 · [繁體中文](../zh-Hant/DEVELOPMENT.zh-Hant.md)

本文档介绍代码结构、构建与测试、代码约定和发布步骤。贡献流程与项目范围见 [CONTRIBUTING.zh-Hans.md](CONTRIBUTING.zh-Hans.md)，远程协议的传输格式见 [Remote Protocol v2](Remote-Protocol.zh-Hans.md)。

## 目录结构

```
RunProcess/
├── App/          应用入口、会话、App Intents
├── ViewModels/   CommandViewModel（输入、输出、补全、历史、错误）
├── Views/        ContentView、RunTextField、OutputTextView、Settings、Help
├── Models/       历史、别名、工作流、路径、远程主机/配对/策略
├── Plugins/      预留的插件契约与标识（尚无运行时）
├── Services/     执行器、持久 shell、远程服务端/客户端
├── Utils/        AppSettings、ANSIParser、ShellQuoting、Keychain 等
└── Resources/    本地化与资源
RunProcessTests/  单元测试与远程协议测试
Docs/             协议文档、发布说明、翻译
PluginAPI/        TypeScript 插件 API 声明（预留，尚无运行时）
```

## 架构

### 应用生命周期与窗口

`RunProcessApp` 拥有 `MenuBarExtra`、设置/帮助场景和 `AppDelegate`。应用以菜单栏附件（`.accessory`）运行并注册全局快捷键；本地按键监听器处理 `⌘W/⌘N/⌘,/⌘H/⌘R/⌘//⌘U/⌘Q`。`AppDelegate` 还负责 Bonjour 发现、Sparkle 更新、远程配对码通知，以及在开启远程控制时启动 `RemoteServerManager`。

每个窗口是一个 `Session`，各自持有 `CommandViewModel`、`SudoAuthManager`、可选的 `PersistentShell` 和当前进程句柄。`SessionManager` 强引用存活的会话。注意不要在窗口、view model 和补全面板之间制造引用环。

### 命令执行

`CommandViewModel.executeCommand` 先对本地命令做预处理（`.app` 路径、自定义路径、工作流、别名），记录历史，然后经 `Session.execute` 路由：

- **远程主机**（窗口绑定了主机）→ 通过加密链路交给 `RemoteExecutor`；开启 PTY 模式或按 `⌘I` 时请求被控端在伪终端中执行
- **强制 PTY**（`⌘I`）或开启 **PTY 模式** → 本地路径使用 `PTYCommandRunner`，在伪终端中执行命令
- **sudo** → `SudoAuthManager`（密码只在内存中使用）
- **Session 模式**（zsh）→ `PersistentShell`
- **默认** → 用选中的 shell 启动 `Process`，注入自定义 PATH、处理超时并杀掉整个进程组

未开启 PTY 模式且未强制 PTY 时，前台交互式命令仍会以 `error.interactive.command` 拒绝。取消逻辑也按同一路由分派，包括取消正在运行的 PTY 执行。`CommandExecutor` 是后台和 App Intents 使用的共享执行服务，支持按次独立取消。`ANSIParser` 负责颜色渲染，`ErrorClassifier` 解释常见错误，`CommandPreprocessor` 判定交互式命令。

### PTY 与交互式终端

PTY 模式在设置 → Session 中独立配置。本地命令通过 `PTYCommandRunner` 在伪终端中运行；Session 模式下常驻 zsh 本身也可以运行在 PTY 中。远程命令同样可以使用 PTY：`RemoteExecutor` 在 `exec-v2` 请求里发送 `usePTY`，被控端通过 `PTYCommandRunner` 执行，`RemoteClient` 通过加密通道上的 `pty-input` / `pty-resize` custom 消息转发终端输入和窗口缩放。`TerminalInteractionDetector` 监听输出中的非 SGR 终端控制序列，在运行时把未列入白名单的 TUI/CLI 工具切换到交互式终端。`TerminalEmulator` 维护 VT100/xterm 屏幕（备用屏、滚动区、宽字符、UTF-8 分块、256/truecolor、DEC 图形），`TerminalView` 负责键盘/输入法、粘贴和窗口缩放（`TIOCSWINSZ` + `SIGWINCH`）。`⌘I` 可强制当前命令走 PTY，终端激活时用于在终端和 RunProcess 输入框之间切换焦点。

### 远程控制

主机端在 `Services/RemoteServerManager.swift`：监听 52731 的 WebSocket 和 52732 的 HTTP 配对端点，通过 Bonjour `_runprocess._tcp` 广播，执行能力开关、违禁词和超时策略，流式转发输出并写审计日志。配对 v2 在 `Models/RemotePairingV2.swift` 中实现（HKDF 密钥派生、HMAC 证明、AES-256-GCM 包装 token）。客户端（`RemoteClient`、`RemoteExecutor`、`RemoteConnectionManager`）为每台主机维护一条带心跳和重连的加密通道。修改任何传输格式前请先阅读 [Remote Protocol v2](Remote-Protocol.zh-Hans.md)。

### 持久化

YAML 存储使用 Yams，位于应用支持目录（`AppEnvironment.appSupportFolderName`）：正式版是 `RunProcess`，Preview 版是 `RunProcess-Beta`，Debug 构建使用 `RunProcess-Debug`（调试不会污染正式版用户数据；Debug 同时使用 `test.` 的 UserDefaults 前缀和 `com.runprocess.remote.debug` 的 Keychain 服务）。`AppSettings` 封装 `UserDefaults`，Preview 版的 key 带 `beta.` 前缀。旧 JSON 文件会自动迁移。

### App Intents

`RunCommandIntent`、`RemoteIntents` 等相关 Intent 向 Shortcuts 和 Siri 暴露命令执行、历史搜索、别名管理及远程命令。

### 插件契约（预留）

`RunProcess/Plugins/PluginContracts.swift` 与 `RunProcess/Plugins/PluginRPC.swift` 是未来 JavaScript/TypeScript 插件宿主的兼容边界。`PluginAPI/runprocess-plugin-api.d.ts` 是面向插件作者的 TypeScript 声明：契约版本 `2` 定义清单（`plugin.yml`，包含 `entryPoint`、权限和扩展点）、43 项权限、18 个扩展点、23 个宿主服务命名空间（128 个方法）、扩展处理器签名，以及 JSON-RPC 2.0 请求/响应/通知信封。Swift 侧的 `PluginHostMethod` 镜像宿主方法目录。声明与 Swift 代码都只是契约：目前不会读取清单、加载或安装 JavaScript、调用处理器或处理 RPC 请求。`testTypeScriptDeclarationMatchesSwiftCatalog` 用于保持 TypeScript 与 Swift 目录一致。

插件存储按渠道预留在 `<Application Support>/<appSupportFolderName>/Plugins`（`DeveloperPaths.pluginsDirectory`），未来的插件功能需要时才会创建目录。开发与调试界面及诊断报告目前刻意不展示插件契约；在运行时实现前不应出现插件相关页面或状态项。同一契约版本内须保持现有标识稳定；修改清单结构、权限标识、宿主方法名或扩展点标识前，先递增 `PluginArchitecture.contractVersion`。TypeScript 插件将编译为 JavaScript 并通过 JSON-RPC 跨越宿主边界；宿主服务以带类型命名空间提供，并受清单权限约束。

## 开发环境

要求：

- macOS 14.5 或更高
- Xcode 16.0 或更高
- Swift 5.9+（随 Xcode 附带）

CI 跑在 `macos-26` runner（arm64）上，使用镜像自带的 Xcode 26。在 Actions 页面手动运行时可切换到 macOS 27 runner（`xcode-27`）并指定具体 Xcode 版本。Preview/Beta 功能可能需要比最低要求更新的 Xcode；只改正式版时 Xcode 16.0 就够。

```bash
git clone https://github.com/CaoHaoran-Dev/RunProcess.git
cd RunProcess
open RunProcess.xcodeproj
```

在 Xcode 中选择 `RunProcess` scheme，按 `⌘B` 构建、`⌘R` 运行。应用以菜单栏附件形式启动，找 `❯_` 图标。Debug 构建的数据存于 `RunProcess-Debug/`。开发 Preview/Beta 功能请用 `RunProcess Preview` scheme（带 `BETA` 标记，数据存于 `RunProcess-Beta/`）。

### 依赖

通过 Swift Package Manager 管理，首次构建自动解析：

- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) —— 全局热键
- [RemoteLinkKit](https://github.com/CaoHaoran-Dev/RemoteLinkKit) —— 远程连接与协议
- [Sparkle](https://sparkle-project.org) —— 更新分发
- [Yams](https://github.com/jpsim/Yams) —— YAML 解析

## 测试

两个测试 Target 分别绑定两个 scheme。`RemoteConnectionTests` 导入 `RunProcess_Preview`，只在 Preview scheme 下编译。

正式版（`RunProcessTests`）：

```bash
xcodebuild test \
  -project RunProcess.xcodeproj \
  -scheme RunProcess \
  -destination "platform=macOS,arch=arm64" \
  CODE_SIGNING_ALLOWED=NO
```

预览/Beta 版（`RunProcessPreviewTests`）：

```bash
xcodebuild test \
  -project RunProcess.xcodeproj \
  -scheme "RunProcess Preview" \
  -destination "platform=macOS,arch=arm64" \
  CODE_SIGNING_ALLOWED=NO
```

只跑单个测试类，用 `-only-testing`：

```bash
xcodebuild test \
  -project RunProcess.xcodeproj \
  -scheme RunProcess \
  -destination "platform=macOS,arch=arm64" \
  -only-testing:RunProcessTests/ShellQuotingTests \
  CODE_SIGNING_ALLOWED=NO
```

CI 对每个 PR 用 Release 构建两个 scheme、用 Debug 跑测试。

## 调试

- **崩溃日志**：`~/Library/Logs/DiagnosticReports/` 下以 `RunProcess-` 开头的文件
- **远程日志**：Console.app 中来自 RunProcess 的日志；远程日志带有 `[Server]`、`[Remote]`、`[Pair]`、`[Session.execute]` 等标签
- **远程调试文件**：DEBUG 构建写入 `/tmp/runprocess-remote-debug.log`（`RemoteDebugLog`）
- **开发阶段追踪**：`/tmp/runprocess-developer-trace.log`，在「开发与调试 → 调试工具 → 阶段追踪」中按阶段开启；只记录元数据，不记录命令正文、路径或输出内容
- **编译标记**：测试 Target 定义 `RUNPROCESS_TEST`（`AppEnvironment.isTest`）；Preview 定义 `BETA`
- **通知图标缓存**：bundle 内 `AppIcon.icns` 的哈希变化时，`AppIconCacheRefresher` 会重新登记 App bundle、清除用户级 IconServices 索引，并重启一次 `iconservicesagent` / `NotificationCenter`（哈希存于 `appIcon.cacheHash.v1`）。Debug 配置也定义了 `RUNPROCESS_TEST`，所以测试环境改用 `XCTestConfigurationFilePath` 判断

`⌘R` 重跑上一条命令；把文件拖进输入框可插入转义后的路径。

## 代码风格

### 通用

- 跟随现有风格，不确定时看邻近代码
- 清晰胜过聪明；函数保持小而专注
- 给不明显的地方加注释，显而易见的不用加

### Swift

- **行长**：目标 120 字符，硬上限 150
- **命名**：类型用 `UpperCamelCase`，成员用 `lowerCamelCase`
- **访问控制**：默认 `private`，需要时才放宽
- **可选值**：避免强解包（`!`），除非不变量明显
- **并发**：跨 actor 使用的数据类型标 `nonisolated`；UI 用 `@MainActor`

### SwiftUI

- 一个文件一个 view（尽量）
- 抽子 view，别把 `body` 嵌太深
- `@State` 给 view 本地状态，`@ObservedObject` 给共享 model
- 内容依赖可选数据时，用 `.sheet(item:)` 而不是 `.sheet(isPresented:)`
- 设置页内容跟随窗口宽度伸缩，不要加固定最大宽度或固定宽度的控件；窗口最小宽度是有侧栏 620pt、仅详情 460pt
- 界面触发的 `ThemeStore` 修改统一走 `AppearancePane` / `ThemePaletteView` 里的延迟辅助方法——在 SwiftUI 视图更新期间发布会触发 “Publishing changes from within view updates” 警告

### 本地化

**所有面向用户的字符串必须本地化。**

- Swift 里用 `NSLocalizedString("key", comment: "")`
- 所有 key 加入 `RunProcess/Resources/Localizable/*.lproj/Localizable.strings` 下的每个文件（`en`、`zh-Hans`、`zh-Hant`、`ja`、`ko`、`fr`、`de`、`es`）
- key 按功能分组（如 `settings.aliases.*`）
- `.strings` 文件保存为 **UTF-8 无 BOM**

缺 key **不会**让构建失败——运行时应用会直接显示原始 key 字符串。提交前请手动检查所有本地化文件。

新增语言：在 `RunProcess/Resources/Localizable/` 下创建 `<code>.lproj/Localizable.strings`（用标准 [BCP 47](https://en.wikipedia.org/wiki/IETF_language_tag) 代码，如 `ja`、`de`、`fr`），复制英文版，只翻译值，切换系统语言验证。

### 注释

代码里大部分注释是中文。注释用哪种语言都可以，reviewer 都能看。

## 数据文件

正式版（`~/Library/Application Support/RunProcess/`）：

```
├── aliases.yml      # 命令别名
├── history.yml      # 命令历史（最多 500 条）
└── paths.yml        # 自定义可执行文件搜索路径
```

预览/Beta 版（`RunProcess-Beta/`）额外包含：

```
├── workflows.yml         # 多行脚本
├── remote_hosts.yml      # 本机可控制的远程主机
├── paired_clients.yml    # 配对到本机的客户端
├── remote_access.yml     # 能力开关 + 违禁词
└── remote_audit.jsonl    # 远程执行审计日志
```

### 外观主题（`Preferences/`）

外观设置写入一个主题文件：

```
Preferences/
├── theme.yml               # 当前主题（窗口、文字、ANSI 配色、布局）
├── .theme-selection        # 显式选中的预设 id（用于内容相同的预设）
├── Themes/<name>/theme.yml # 用户保存 / 导入的预设
├── Themes/<name>/Backgrounds/<uuid>.<ext> # 预设背景图
├── Themes/<name>/info.yml  # 可选的作者 / 版本 / 描述等属性
└── Current/Backgrounds/<uuid>.<ext> # 未保存当前主题的背景图
```

`ThemeStore` 负责这个文件（`RunProcess/Models/ThemeStore.swift`）。首次启动时迁移旧的 `appearance.style`、`output.colorsEnabled`、`outputColorScheme` 三个值；之后 `theme.yml` 是主题内容的唯一真源。`.theme-selection` 旁车文件记录显式选中的预设，使内容相同的预设也能分别选中；文件缺失或失效时回退到按内容匹配。保存会延迟合并；解析失败时先备份再回退到默认主题，不静默覆盖用户文件。颜色使用 `#RRGGBB`，非法值回退默认；字号、内边距越界会被收敛。每个用户预设是一个文件夹，包含 `theme.yml`、`Backgrounds/` 下的背景图和可选的 `info.yml`。当前主题直接引用预设文件夹里的 `Backgrounds/<uuid>.<ext>`，不再复制；只有未保存主题自己的背景图放在 `Current/Backgrounds/`。旧的根 `Preferences/Backgrounds/` 会自动迁移并删除。导出会将该文件夹打包为 `.rtp`（RunProcess Theme Package）压缩包；导出高级选项可以选择在包内加入 `info.yml`（作者、版本、描述、主页、许可证）。旧版平铺的 `<name>.yml` 预设会自动迁移，旧版 YAML 导入仍然支持。

改 schema 时：保持旧数据可读，用真实的旧文件测试迁移，不要静默丢弃用户数据；新增文件时同步更新本节。

## 发布流程（仅维护者）

1. 更新 `Info.plist` 里的 `CFBundleShortVersionString` 和 `CFBundleVersion`
2. 功能有变就更新 README
3. 提交 `Release vX.Y.Z`
4. 用附注标签打 `vX.Y.Z` 并推送
5. 在 GitHub 创建 Release：标题 `RunProcess vX.Y.Z`，双语说明（英文在前，中文在后），附上 `RunProcess.zip`
6. 用 `xcodebuild archive` 打包。有公证凭据则公证；当前公开版本**未**公证，用户首次打开需点「仍要打开」
