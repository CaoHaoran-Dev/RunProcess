<div align="center">

<img src="../../Images/AppIcon.png" width="112" alt="RunProcess 应用图标">

<h1>RunProcess</h1>

<p><strong>macOS 上的 Spotlight 风格命令启动器。</strong><br>
一个快捷键，真实 shell，输出清晰可读。</p>

<p>
  <a href="#系统要求"><img src="https://img.shields.io/badge/macOS-13.0%2B-1c1c1e?style=flat-square&logo=apple&logoColor=white" alt="macOS 13+"></a>
  <a href="#技术栈"><img src="https://img.shields.io/badge/SwiftUI-native-F05138?style=flat-square&logo=swift&logoColor=white" alt="SwiftUI"></a>
  <a href="Releases-Notes/Stable/Release-Notes-3.7.1.zh-Hans.md"><img src="https://img.shields.io/badge/release-3.7.1-0A84FF?style=flat-square" alt="Release 3.7.1"></a>
  <a href="LICENSE.zh-Hans.md"><img src="https://img.shields.io/badge/license-MIT-2EA44F?style=flat-square" alt="MIT License"></a>
</p>

<p>
  <a href="#安装"><strong>下载</strong></a> ·
  <a href="#功能">功能</a> ·
  <a href="#快捷键">快捷键</a> ·
  <a href="#远程-mac">远程 Mac</a> ·
  <a href="#从源码构建">从源码构建</a>
</p>

<p><a href="../../README.md">English</a> · 简体中文 · <a href="../zh-Hant/README.zh-Hant.md">繁體中文</a></p>

</div>

<!-- 彩蛋线索：这篇 README 的源码里藏着 3 条注释。你找到了几条？ -->

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../../Images/RunProcessDemo-Dark.png">
    <img src="../../Images/RunProcessDemo-Light.png" alt="RunProcess 运行 fastfetch" width="100%">
  </picture>
</p>

RunProcess 是一个轻量的 macOS 命令启动器，灵感来自 Windows 的「运行」对话框，但跑在真正的 shell 上。一个快捷键叫出来，输入命令，直接看结果——支持 ANSI 颜色、Tab 补全、历史、别名、sudo 和远程 Mac。

> [!NOTE]
> **3.7.1 新内容** — 主题预设库与 `.rtp` 主题包、开发与调试窗口、SF Symbols 输出提示、极简模式终端，以及窗口关闭和主题相关修复。[查看发行说明 →](Releases-Notes/Stable/Release-Notes-3.7.1.zh-Hans.md)

<!-- 第 2 条：安装只有三步，但大多数人会跳过第三步。 -->

## 安装

### 下载

| 通道 | 说明 | 下载 |
| :--- | :--- | :--- |
| **正式版** | 当前发布版本（3.7.1） | [RunProcess.zip](https://downloads.caohaoran.dpdns.org/downloads/runprocess/RunProcess.zip) |
| **预览版** | 独立数据目录和更新源的测试通道；可能不稳定 | [RunProcess-Preview.zip](https://downloads.caohaoran.dpdns.org/downloads/runprocess/RunProcess-Preview.zip) |

1. 下载并解压。
2. 把 `RunProcess.app` 拖进 `/Applications`。
3. 启动应用，按 `⌘⌥R`。

> [!WARNING]
> RunProcess 未经过 Apple 公证。如果首次启动被 macOS 拦截，请打开 **系统设置 → 隐私与安全性**，点击 **仍要打开**。

预览版把数据存放在 `~/Library/Application Support/RunProcess-Beta/`，并使用独立的更新源，可以和正式版并存。[了解预览版 →](About-Preview-Version.zh-Hans.md)

### Homebrew

```bash
brew tap CaoHaoran-Dev/apptap
brew trust CaoHaoran-Dev/apptap
brew install runprocess
```

> 这个 tap 里的 cask 可能落后于上面的下载包。运行 `brew info runprocess` 查看实际会安装的版本。

### 系统要求

- macOS 13.0 或更高版本
- Apple Silicon 或 Intel

## 功能

| 能力 | 你能得到 |
| :--- | :--- |
| **直接执行** | 任意 shell 命令，实时输出；完整 ANSI（8/16/256 色与 24 位真彩色）、Tab 补全、多行输入、拖拽文件路径、YAML 工作流，以及可运行 vim、nano、htop、less 等程序的内置 PTY 终端。 |
| **快速找回** | 按 frecency 排序的历史（`↑` / `↓`）、`⌘H` 模糊搜索、别名（可在执行时保留不展开）、命令建议、自定义可执行路径。 |
| **原生体验** | 经典或极简窗口、无 / 毛玻璃 / 液态玻璃、带 `.rtp` 主题包的缩略图主题预设库、紧凑的 Spotlight 风格面板、多窗口（各自独立会话）、失焦自动隐藏、应用内帮助。 |
| **保持掌控** | sudo 密码只存在内存；可选「始终以 root 执行」、持久会话 shell、自定义 shell 和工作目录、可读的错误解释。 |
| **远程 Mac** | 配对另一台 Mac，每台主机一条加密流式连接；远程命令可在被控端 PTY 中运行并同步输入与窗口缩放，被控端掌握 shell/PATH/超时，并按能力逐项授权、支持违禁词和审计日志。 |
| **按你的习惯来** | App Intents 接入快捷指令和 Siri；自定义 `❯_` 菜单栏图标；八种界面语言；以及用于调整执行限制、查看日志和管理主题的「开发与调试」窗口。 |

## 使用

点击菜单栏的 `❯_` 图标（或按 `⌘⌥R`），输入命令，按 `Enter`。

| 试试这个 | 会发生什么 |
| :--- | :--- |
| `ls ~/Downloads` | 列出文件 |
| `open .` | 在 Finder 中打开当前目录 |
| `git status` | 显示 Git 状态（带颜色） |
| `/System/Applications/Calculator.app` | 启动计算器，`open` 前缀会自动补上 |

> [!TIP]
> 从 Finder 拖入文件会自动插入转义后的路径。`Tab` 打开补全浮窗，`↑` / `↓` 浏览历史，`⇧Enter` 换行。

## 快捷键

| 操作 | 按键 | 操作 | 按键 |
| :--- | :--- | :--- | :--- |
| 显示 / 隐藏窗口 | `⌘⌥R` | 执行 | `Enter` |
| 新建窗口 | `⌘N` | 换行 | `⇧Enter` |
| 隐藏窗口 | `⌘W` | 补全 | `Tab` |
| 打开设置 | `⌘,` | 历史 | `↑` / `↓` |
| 打开帮助 | `⌘/` | 历史搜索 | `⌘H` |
| 强制 PTY / 终端输入 | `⌘I` | | |
| 检查更新 | `⌘U` | 重新执行上一条 | `⌘R` |
| 退出 | `⌘Q` | | |

`⌘⌥R` 可在 **设置 → 通用** 中自定义。

## 界面

### 界面模式

在 **设置 → 外观 → 界面模式** 中：

| 模式 | 长这样 | 适合 |
| :--- | :--- | :--- |
| **经典** | 标准窗口，包含输入框、sudo 开关和输出区 | 长输出和仔细查看 |
| **极简** | 类似 Spotlight 的单行输入，只有在有输出时才展开 | 快速执行一条命令 |

修改后只对新打开的窗口生效。

### 外观与个性化

**设置 → 外观** 分为「界面、主题、窗口、文字、终端配色、布局」六组。

| 设置 | 作用 |
| :--- | :--- |
| 窗口材质 | 纯色、毛玻璃（`NSVisualEffectView`）或液态玻璃（macOS 26+） |
| 强调色 | 跟随系统强调色，或从预设 / 自定里选 |
| 背景图 | 可选的窗口背景图，可调不透明度 |
| 文字 | 输入、输出、终端分别设置字体、字号与颜色 |
| 终端配色 | ANSI 16 色的浅色、深色调色板，带编辑器 |
| 布局 | 宽松、标准、紧凑，或自定内容内边距 |
| 主题预设 | 缩略图主题库；保存、重命名、删除、导入、导出、重新载入、恢复默认主题 |

主题保存在 `~/Library/Application Support/RunProcess/Preferences/theme.yml`，Beta / Debug 构建使用各自的数据目录。用户保存与导入的预设以文件夹形式放在 `Preferences/Themes/`，每个文件夹包含 YAML、背景图和可选的 `info.yml` 属性。当前主题直接引用预设文件夹里的 `Backgrounds/` 图片，不再额外复制；只有未保存主题自己的背景图放在 `Preferences/Current/Backgrounds/`。外观页顶部显示当前主题的预览和名称，下方以缩略图列出其他预设；缩略图按当前 macOS 版本和浅色 / 深色外观渲染真实窗口与系统壁纸。点按缩略图即可应用。在当前主题预览旁的「更多」菜单中可以把当前外观保存为命名主题、导入 `.rtp` 主题包或 YAML 主题，或导出为 `.rtp`（RunProcess Theme Package）压缩包；导出高级选项可以选择附加 `info.yml`，填写作者、版本、描述、主页、许可证等说明信息。右键主题可以查看或编辑属性、导出，以及重命名或删除已保存的主题；内置默认主题不可重命名或删除。页面底部的「恢复默认主题…」只重置主题。macOS 15 及以下默认毛玻璃，macOS 26 及以上默认液态玻璃；不支持的系统会隐藏液态玻璃选项。外观作用于主窗口、建议面板和「关于」窗口；设置与帮助沿用系统外观。

### 窗口行为

RunProcess 是菜单栏应用：Dock 图标隐藏，主窗口是紧凑的 Spotlight 风格面板，会随输出内容展开。默认失去焦点后自动隐藏所有窗口，和 Spotlight 一致，可在 **设置 → 通用** 中关闭。

### 帮助

按 `⌘/` 或从菜单栏选择 **RunProcess 帮助**。帮助窗口有侧边栏，涵盖概述、键盘快捷键、命令技巧、会话模式、PTY 模式、以 root 执行、别名、外观和远程执行。外观主题里介绍了主题预设、窗口材质、文字设置、终端配色和布局密度。

## 开发与调试

在菜单栏打开 **设置** 时按住 **Option**，菜单项会变为 **开发与调试…**；点按即可打开。

| 分区 | 作用 |
| :--- | :--- |
| **概览** | 构建与运行环境信息；复制诊断报告；在 Finder 中显示数据目录。 |
| **执行** | 调整本地命令超时时间（5–300 秒）和最大输出大小（1–50 MB），或恢复默认值。输出上限适用于本地命令、PTY 输出和持久 Shell 会话；交互式 PTY 会话和远程命令不受超时限制。 |
| **底层配置** | 设置 PTY 初始列数与行数、WebSocket 端口、配对 HTTP 端口、心跳间隔与超时、远程输出与文件传输上限；还可以编辑原始偏好设置（JSON）和数据文件（YAML），保存需要 macOS 授权。端口修改在重启远程服务后生效。 |
| **调试工具** | 从磁盘重新载入主题；查看并重启远程服务；启用、在 Finder 中显示或清空远程调试日志；开启命令预处理、补全候选、输出渲染或错误解释的阶段追踪。追踪只记录各阶段的元数据，不记录命令正文、路径或输出内容。 |
| **存储与日志** | 显示应用数据、主题和日志的位置，每一项都可以在 Finder 中显示。 |
| **高风险操作** | 清除命令历史、命令别名、工作流、自定义路径、当前主题、远程主机或已配对客户端，以及重置全部设置。每项操作都需要输入密码通过 macOS 授权。 |

部分更改需重启应用后生效。原始配置编辑器和破坏性操作都受系统授权提示保护。

## Shell 与执行

### Shell

在 **设置 → 通用 → Shell** 中选择执行命令所用的 Shell。RunProcess 支持自定义 Shell，例如 `bash`、`fish`，但 **会话模式** 和 **自定义 PATH 注入** 需要 `zsh`。

### 会话模式

在 **设置 → 会话** 中开启。只影响新打开的窗口。

会话模式下，每个窗口持有一个长驻 `zsh` 进程，`cd`、`export` 等命令会在该窗口的后续命令中生效，行为更像真实终端。

窗口标题会显示为 `RunProcess - 会话模式 — <当前目录>`。

| 行为 | 非会话模式 | 会话模式 |
| :--- | :--- | :--- |
| `cd` 后下一条命令 | 仍在默认工作目录 | 已切换到新目录 |
| `export` 后下一条命令 | 环境变量丢失 | 环境变量保留 |
| 启动开销 | 每条命令新开 shell | 一次启动，后续复用 |
| 隔离性 | 完全隔离 | 会话内共享状态 |

### PTY 模式

在 **设置 → 会话 → PTY 模式** 中开启后，命令会在伪终端（PTY）中执行，vim、nano、htop、less 等需要真实 TTY 的交互式程序可以在 RunProcess 中运行。会话模式的窗口以及后台和快捷指令执行也会使用 PTY。

PTY 输出会显示在内置终端视图中，支持键盘和输入法、粘贴以及窗口缩放。未被识别为交互式的命令在开始使用终端控制序列时也会自动切换到终端。按 `⌘I` 可以强制当前命令走 PTY；终端激活时用于在终端和输入框之间切换焦点。

在极简界面模式下，交互式终端以紧凑的玻璃卡片显示：顶部是输入行，下面依次是终端提示条和终端内容。

远程命令也可以使用被控端的 PTY。开启 PTY 模式或按 `⌘I` 后，终端尺寸、键盘输入和窗口缩放会通过加密连接同步。

### Sudo

勾选「以 root 执行」后执行命令，会弹出密码框。

每次执行 sudo 命令都需要重新输入密码。密码仅在当次执行期间存在于内存中，不会被存储或记录。

在 **设置 → Sudo** 中开启 **默认以 root 执行**，主界面的 sudo 开关会锁定为开且不可改，图标变成实心锁。每次执行仍会弹出密码框。

### 路径

**设置 → 路径** 面板有两个部分。

**默认工作目录** 配置新窗口的工作目录。不设置时使用用户主目录；如果设置的路径不存在，会自动回退到用户主目录，并在设置面板中显示警告。

**自定义路径** 添加文件夹，里面的命令行工具和 `.app` 可以直接用名字运行。

| 输入 | 运行 |
| :--- | :--- |
| `myscript`（在 `~/bin`，已添加到这里） | `~/bin/myscript` |
| `fastfetch`（Homebrew 安装） | `/opt/homebrew/bin/fastfetch` |
| `Safari`（`/Applications` 已添加到这里） | `/Applications/Safari.app` |

这里的文件夹会被 **追加到 PATH**，所以系统 PATH 和你配置文件里设置的 PATH 都会保留。命令行工具由 Shell 自己按 PATH 查找。`.app` 会大小写不敏感匹配，并通过 `open` 启动。

自定义路径存放在 `~/Library/Application Support/RunProcess/paths.yml`：

```yml
paths:
  - /Applications
  - ~/bin
  - /opt/homebrew/bin
```

修改后立即生效。自定义 PATH 注入需要 `zsh`。

### 别名

别名让你为常用命令定义短名称。在补全浮窗里，别名排在历史和命令建议前面，工作流则排在最前。

| 别名 | 展开为 |
| :--- | :--- |
| `gs` | `git status` |
| `gp` | `git pull --rebase` |
| `ll` | `ls -lah` |
| `serve` | `python3 -m http.server 8000` |

自定义别名存放在 `~/Library/Application Support/RunProcess/aliases.yml`：

```yml
aliases:
  - name: gs
    expansion: git status
  - name: serve
    expansion: python3 -m http.server 8000
    keepAliasOnExecute: true
```

别名默认会在执行时展开。设置 `keepAliasOnExecute: true`（或在别名编辑器中开启「执行时显示不展开」）后，输入框和历史会保留别名，但仍执行展开后的命令。

手动改文件后需要重启应用；在 **设置 → 别名** 里做的修改会立即生效。

### 命令历史

你在窗口里执行的每条命令都会记录。历史支撑两个功能：

- **`↑` / `↓` 浏览** —— 按 frecency 排序：频次高、最近用过的排前面
- **`⌘H` 搜索** —— 全量模糊匹配（`gst` 能匹配到 `git status`）

历史存放在 `~/Library/Application Support/RunProcess/history.yml`（预览版使用 `RunProcess-Beta`）。最多 500 条，超出时先淘汰最久未用的。可以在菜单栏点 **清除命令历史** 清空全部。

### 工作流

在 **设置 → 工作流** 中保存多行脚本，然后在输入框里输入工作流名称即可执行。它们存放在 `~/Library/Application Support/RunProcess/workflows.yml`：

```yml
workflows:
  - name: deploy
    description: Deploy to production
    commands: |
      git pull
      npm run build
```

## 远程 Mac

RunProcess 可以操作另一台开启了 **设置 → 远程 → 允许远程控制** 的 Mac。

| 角色 | 负责 |
| :--- | :--- |
| **被控端** | 掌握能力（命令、工作流、root、别名、历史、文件）、违禁词、最大超时、已配对客户端和审计日志。命令使用被控端自己的 shell、工作目录和 PATH；root 命令仍需要被控端的「以 root 执行」权限。 |
| **控制端** | 在 **设置 → 远程 → 添加主机** 里配对一次，然后在菜单栏的「远程」子菜单里选择主机。配对过程加密，并使用挑战响应认证；token 存在 Keychain。 |
| **链路** | 每台主机一条常驻加密连接，带心跳、流式输出、取消和超时；取消或超时会终止整个远端进程组。 |

配对分三步：

1. 在被控端开启 **允许远程控制**，并授予需要的能力。
2. 在控制端打开 **设置 → 远程 → 添加主机**，填入地址、端口和 6 位配对码。
3. 在菜单栏的「远程」子菜单里选择主机。

> [!IMPORTANT]
> 3.7.1 使用 v2 协议。使用远程 PTY 需要两台 Mac 都更新；现有 v2 配对继续有效。旧版被控端会忽略 PTY 请求并继续走管道执行路径；v1 配对会被拒绝，不会降级。

协议细节见 [远程协议 v2](Remote-Protocol.zh-Hans.md)。

## 快捷指令 (App Intents)

RunProcess 接入了 macOS 快捷指令和 Siri，你可以使用以下动作：

- **运行命令** —— 在后台执行命令并返回输出
- **搜索命令历史** —— 查找以前执行过的命令
- **添加别名** —— 通过快捷指令自动创建别名
- **清除命令历史** —— 清空所有记录
- **运行远程命令** —— 在已配对的 Mac 上执行命令
- **搜索远程历史** —— 搜索已配对 Mac 的命令历史

## 更新

RunProcess 使用 [Sparkle](https://sparkle-project.org) 分发更新。

- **检查更新** —— 菜单栏，或按 `⌘U`
- **自动检查** —— 每天一次，在 **设置 → 更新** 中切换
- **自动下载** —— 在 **设置 → 更新** 中切换；安装仍需确认

更新包经过加密签名，安装前会验证。

## 数据文件

RunProcess 把用户数据存在 `~/Library/Application Support/RunProcess/`（预览版使用 `RunProcess-Beta`，Debug 构建使用 `RunProcess-Debug`）：

```
├── aliases.yml         # 命令别名
├── history.yml         # 命令历史（最多 500 条）
├── paths.yml           # 自定义可执行文件搜索路径
├── workflows.yml       # 多行工作流
├── remote_hosts.yml    # 本机可以控制的远程主机
├── paired_clients.yml  # 允许控制本机的设备
├── remote_access.yml   # 远程权限和违禁词
└── remote_audit.jsonl  # 远程执行审计日志
```

旧的 JSON 文件（`aliases.json`、`history.json`）首次启动会自动迁移。

## 更多运行方式

### 每夜构建

预览版还会由 [Night Build 工作流](https://github.com/CaoHaoran-Dev/RunProcess/actions/workflows/nightly.yml) 打包：北京时间每晚 22:00 定时触发，也可手动运行。每次运行会把 `RunProcess-Preview.YYYY.MM.DD.zip`（日期取北京时间）上传到该次运行的 **Artifacts**，下载需要登录 GitHub。

### 在线体验

访问 GitHub Pages：[Process WebHub](https://CaoHaoran-Dev.github.io/Process-WebHub/runprocess)。

## 语言

RunProcess 支持英文、简体中文、繁体中文、日文、韩文、法文、德文和西班牙文。如果想单独给 RunProcess 换个语言，去 **系统设置 → 通用 → 语言与地区 → 应用程序** 里选。这个功能需要 macOS 13 及以上。

## 从源码构建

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

产物在 `build/Build/Products/Release/RunProcess.app`。把 `-scheme RunProcess` 换成 `-scheme "RunProcess Preview"` 可以构建预览版，产物在 `build/Build/Products/Release/RunProcess Preview.app`。需要 Xcode 16.0 或更高版本。

## 技术栈

| 层 | 使用 |
| :--- | :--- |
| 语言与界面 | Swift、SwiftUI |
| 更新 | [Sparkle](https://sparkle-project.org) |
| 全局快捷键 | [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) |
| 远程连接 | RemoteLinkKit（Swift Package） |
| 配置 | YAML（[Yams](https://github.com/jpsim/Yams)） |
| 开发方式 | 人类提需求，AI 写代码 |

> 代码 100% 由 AI 生成，人类负责审美、挑刺和说「再改改」。

<!-- 第 3 条：能读到这里的人，耐心都不错。 -->

## 开发故事

B 站看多了「我修复了 Linux 运行框」的视频，手痒在 macOS 上也搞了一个。

本质就是个外壳套了个玻璃皮肤，输入什么执行什么。只不过这个外壳后来学会了配对 Mac、记录历史，还会在 sudo 前认真问你密码。

AI 写代码，人类提需求，一下午搞定。这就是 2026 年的开发方式。

## 冷知识

- 菜单栏图标是模板图：浅色菜单栏下自动变黑，深色下自动变白，不用两套图。
- 命令历史按 frecency 排序，最多 500 条；你越用它，它越懂你。
- 默认 shell 是 `/bin/zsh`，也可以换 `bash` 或 `fish`；只是会话模式和自定义 PATH 会罢工。
- 「RunProcess」不是缩写，就是字面意思：run a process。

## 彩蛋

<details>
<summary>点开有惊喜（真的）</summary>

你居然真的点开了。

好吧，告诉你几个秘密：

1. 菜单栏图标里的 `❯` 是专门选的，尖角比 `>` 更圆，和 macOS 的圆角更搭。
2. App 图标和菜单栏图标都保留了 `>_` 的轮廓：一个有玻璃底，一个是单色模板图。
3. 这个项目最早是在一个下午写完的——至少人类是这么跟 AI 说的。
4. 这篇 README 的源码里还藏着几条注释。你已经找到几条了？

现在可以关掉了。去跑个 `fastfetch` 吧。

</details>

```console
❯_ echo "there is no place like ~"
there is no place like ~
❯_ sudo make me a sandwich
Password:
Okay.
❯_ _
```

## 贡献

欢迎提交 PR 或反馈问题！开发环境、代码风格和 PR 规范请先阅读 [贡献指南](CONTRIBUTING.zh-Hans.md)。

安全问题：请不要开公开 issue，请通过 [GitHub Security Advisories](https://github.com/CaoHaoran-Dev/RunProcess/security/advisories/new) 私密报告，详见 [SECURITY.zh-Hans.md](SECURITY.zh-Hans.md)。

本项目基于 [MIT License](LICENSE.zh-Hans.md) 开源。

<div align="center">
  <sub>MIT © 2026 <a href="https://github.com/CaoHaoran-Dev">CaoHaoran-Dev</a></sub>
</div>

<!-- 骗你的，其实有 4 条。 -->
