# RunProcess

> 给 macOS 做的“伪 Windows 运行框” —— 能跑真命令，有玻璃质感，常驻菜单栏
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../../Images/RunProcessDemo-Dark.png">
  <img alt="RunProcess Image" src="../../Images/RunProcessDemo-Light.png">
</picture>

> [English](../../README.md) · 简体中文 · [繁體中文](../zh-Hant/README.zh-Hant.md)

---

## 这是什么

B 站看多了“我修复了 Linux 运行框”的视频，手痒在 macOS 上也搞了一个。

本质就是个外壳套了个玻璃皮肤，输入什么执行什么。

---

## 功能

- **命令执行** —— 输入命令，执行，实时看输出/报错
- **ANSI 颜色** —— 完整支持 8/16/256 色和 24 位真彩色。`git status`、`ls -G`、`grep --color` 等输出会带颜色显示
- **Tab 补全** —— 别名、命令历史、系统命令、文件路径
- **命令历史** —— `↑` / `↓` 按 frecency（频次 × 最近使用）排序浏览
- **历史搜索** —— 按 `⌘H` 全量模糊搜索历史命令
- **别名** —— 定义 `gs` → `git status` 之类的短名称，补全里排最前
- **自定义路径** —— 添加 `/Applications`、`~/bin` 等文件夹。里面的命令行工具可直接用名字运行；`.app` 也可直接用名字启动（如 `Safari`）
- **拖拽文件** —— 从 Finder 拖入，自动转义路径
- **Root 执行** —— 勾选后弹密码框，密码仅在当次执行期间存在于内存，不存储不记录
- **默认 Sudo** —— 可把主界面锁定为“始终以 root 执行”
- **全局热键** —— `⌘⌥R` 显示/隐藏窗口（可在设置中自定义）
- **菜单栏常驻** —— Dock 不显示
- **三种外观** —— 无、毛玻璃、液态玻璃（macOS 26+）。主界面、设置、帮助、关于、密码框全部跟随
- **两种界面模式** —— 经典（Classic）和极简（Lite），随时切换
- **浮动窗口** —— 类似 Spotlight，窗口宽度平滑动画
- **多行输入** —— `Shift+Enter` 换行
- **多窗口** —— 每个窗口独立会话
- **会话模式（可选）** —— 持久 shell，`cd` / `export` 跨命令生效
- **自定义 Shell** —— 支持在设置中更换 Shell（会话模式和自定义 PATH 注入需 zsh）
- **自定义默认工作目录**
- **错误解释** —— 自动识别 `command not found` 等常见错误并追加人类可读的解释
- **失去焦点时自动隐藏**
- **快捷指令 (App Intents)** —— 支持通过 Siri 或 macOS 快捷指令运行命令、搜索历史、添加别名
- **应用内帮助** —— 仿 macOS Help Viewer 的侧边栏式帮助窗口
- **远程执行** —— 配对另一台 Mac，在上面执行命令、工作流和 sudo；使用常驻加密连接并流式输出，被控端掌握 shell、工作目录、PATH、超时等执行设置，并按能力逐项授权、支持违禁词和审计日志
- **工作流** —— 存放在 `workflows.yml` 里的多行脚本，用短名称触发
- **本地化** —— 英文、简体中文、繁体中文

---

## 使用

打开应用，菜单栏点 ⚡，输入命令，按回车。

| 输入 | 效果 |
| :--- | :--- |
| `ls ~/Downloads` | 列文件 |
| `open .` | Finder 打开当前目录 |
| `git status` | git 状态（带颜色） |
| `/System/Applications/Calculator.app` | 自动加 `open`，启动计算器 |

---

## 快捷键

| 按键 | 作用 |
| :--- | :--- |
| `⌘⌥R` | 全局显示/隐藏窗口（可在设置中自定义） |
| `⌘U` | 检查更新 |
| `⌘N` | 新建窗口 |
| `⌘H` | 打开命令历史搜索 |
| `⌘R` | 重新执行上一条命令 |
| `⌘,` | 打开设置 |
| `⌘/` | 打开帮助 |
| `⌘W` | 隐藏窗口 |
| `⌘Q` | 退出 |
| `Enter` | 执行 |
| `Shift + Enter` | 换行 |
| `Tab` | 补全浮窗 |
| `↑` / `↓` | 浏览历史命令 |

---

## 外观与界面

### 界面模式

在 **设置 → 外观 → 界面模式** 中，你可以选择主界面的样式：

- **经典** —— 标准的窗口样式，包含输入框、sudo 开关和输出区域。
- **极简** —— 类似 Spotlight 的单行输入框，只有在有输出时才会平滑展开。

*注意：修改界面模式后，仅对**新打开的窗口**生效。*

### 外观样式

在 **设置 → 外观** 中选择：

| 模式 | 说明 | 支持系统 |
| :--- | :--- | :--- |
| 无 | 系统窗口纯色背景 | macOS 13.0+ |
| 毛玻璃 | `NSVisualEffectView` 模糊 | macOS 13.0+ |
| 液态玻璃 | 原生 Liquid Glass 材质 | macOS 26+ |

macOS 15 及以下默认毛玻璃，macOS 26 及以上默认液态玻璃。不支持的系统上“液态玻璃”选项会被隐藏。

---

## 窗口行为

默认情况下，应用失去焦点时所有窗口自动隐藏，行为和 Spotlight 一致。可以在 **设置 → 通用** 中关闭。

---

## 会话模式

在 **设置 → 会话** 中开启。开启后只影响 **新打开的窗口**。

会话模式下，每个窗口持有一个长驻 `zsh` 进程，`cd`、`export` 等命令会在该窗口的后续命令中生效，行为更像真实终端。

会话模式的窗口标题会显示为 `RunProcess - 会话模式 — <当前目录>`。

| 行为 | 非会话模式 | 会话模式 |
| :--- | :--- | :--- |
| `cd` 后下一条命令 | 仍在默认工作目录 | 已切换到新目录 |
| `export` 后下一条命令 | 环境变量丢失 | 环境变量保留 |
| 启动开销 | 每条命令新开 shell | 一次启动，后续复用 |
| 隔离性 | 完全隔离 | 会话内共享状态 |

---

## 命令历史

每条执行过的命令都会记录。历史支撑两个功能：

- **`↑` / `↓` 浏览** —— 按 frecency 排序：频次高、最近用过的排前面
- **`⌘H` 搜索** —— 全量模糊匹配（`gst` 能匹配到 `git status`）

历史存放在：
`~/Library/Application Support/RunProcess/history.yml`

*(注：Preview/Beta 版的路径为 `RunProcess-Beta`)*

最多 500 条，超出时先淘汰最久未用的。

在菜单栏里点 **清除命令历史** 可以清空全部。

---

## 别名

别名让你为常用命令定义短名称，在补全浮窗里排最前。

内置示例：

| 别名 | 展开为 |
| :--- | :--- |
| `gs` | `git status` |
| `gp` | `git pull --rebase` |
| `ll` | `ls -lah` |
| `serve` | `python3 -m http.server 8000` |

自定义别名存放在：
`~/Library/Application Support/RunProcess/aliases.yml`

格式：

```yml
aliases:
  - name: gs
    expansion: git status
  - name: serve
    expansion: python3 -m http.server 8000
```

改完重启应用生效。

---

## 路径

**设置 → 路径** 面板有两个部分。

### 默认工作目录

配置新窗口的工作目录。不设置时使用用户主目录。只影响新打开的窗口。

如果设置的路径不存在（比如目录被删除），会自动回退到用户主目录，并在设置面板中显示警告。

### 自定义路径

添加文件夹，里面的命令行工具和 `.app` 可直接用名字运行。

| 输入 | 运行 |
| :--- | :--- |
| `myscript`（在 `~/bin`，已添加到这里） | `~/bin/myscript` |
| `fastfetch`（Homebrew 安装） | `/opt/homebrew/bin/fastfetch` |
| `Safari`（`/Applications` 已添加到这里） | `/Applications/Safari.app` |

这里的文件夹会被**追加到 PATH**，所以系统 PATH 和你配置文件里设置的 PATH 都会保留。命令行工具由 Shell 自己按 PATH 查找。`.app` 会大小写不敏感匹配，并通过 `open -b <bundleId>` 启动。

自定义路径存放于：
`~/Library/Application Support/RunProcess/paths.yml`

格式：

```yml
paths:
  - /Applications
  - ~/bin
  - /opt/homebrew/bin
```

修改后立即生效。*(注：自定义 PATH 注入需使用 `zsh`)*。

---

## Shell

在 **设置 → 通用 → Shell** 中，可以切换执行命令所使用的 Shell。RunProcess 支持自定义 Shell（如 `bash`、`fish`），但**会话模式**和**自定义 PATH 注入**功能仅支持 `zsh`。

---

## Sudo

勾选“以 root 执行”后执行命令，会弹出密码框。

**每次执行 sudo 命令都需要重新输入密码。** 密码仅在当次执行期间存在于内存中，不会被存储或记录。

### 默认 Sudo

在 **设置 → Sudo** 中开启 **默认以 root 执行**，主界面的 sudo 开关会锁定为开且不可改，图标变成实心锁。每次执行仍会弹出密码框。

## 远程执行

RunProcess 可以操作另一台开启了 **设置 → 远程 → 允许远程控制** 的 Mac。

- **被控端（被操作的 Mac）** — 决定所有关键设置：能力（命令、工作流、root、别名、历史、文件）、违禁词、最大超时、已配对客户端和远程审计日志。远程命令使用被控端自己的 shell、工作目录和自定义 PATH；root 命令仍然需要被控端的「以 root 执行」权限。
- **控制端（发起操作的 Mac）** — 在 **设置 → 远程 → 添加主机** 里配对一次（地址、端口、6 位配对码），然后在菜单栏的「远程」子菜单里选择主机。配对 token 存在 Keychain；配对响应加密，会话认证使用挑战响应，token 不会明文传输。
- **执行** — 每台主机一条加密常驻连接，带心跳；命令执行时流式回显，支持取消和超时。超时或取消会杀掉整个远端进程组。
- **升级后重新配对** — v2 协议与旧 v1 握手不兼容。两台 Mac 都更新后，请重新配对主机。

协议细节见 [远程协议 v2](Remote-Protocol.zh-Hans.md)。

---

## 快捷指令 (App Intents)

RunProcess 接入了 macOS 快捷指令和 Siri，你可以使用以下动作：

- **运行命令** —— 在后台执行命令并返回输出。
- **搜索命令历史** —— 查找以前执行过的命令。
- **添加别名** —— 通过快捷指令自动创建别名。
- **清除命令历史** —— 清空所有记录。

---

## 更新

RunProcess 使用 [Sparkle](https://sparkle-project.org) 分发更新。

- **检查更新** —— 在菜单栏里（`⌘U`）
- **自动检查** —— 设置 → 更新 里的开关。每天在后台自动检查一次
- **自动下载** —— 设置 → 更新 里的开关。安装仍需确认

更新包经过加密签名，安装前会验证。

---

## 帮助

按 **`⌘/`** 或从菜单栏选 **RunProcess 帮助**。帮助窗口左侧是主题列表：概述、键盘快捷键、命令技巧、会话模式、以 root 执行、别名、外观，以及远程执行。

侧边栏顶部有搜索框，可按标题过滤主题。

---

## 语言

支持英文、简体中文、繁体中文。如果想单独给 RunProcess 换个语言，去 **系统设置 → 通用 → 语言与地区 → 应用程序** 里选。这个功能需要 macOS 13 及以上。

---

## 系统要求

macOS 13.0+，Apple Silicon / Intel 都行

---

## 安装

### 下载（推荐）

请按需选择要安装的版本：

- **正式版**：[下载 RunProcess.zip](https://downloads.caohaoran.dpdns.org/downloads/runprocess/RunProcess.zip)
- **预览版**：[下载 RunProcess-Preview.zip](https://downloads.caohaoran.dpdns.org/downloads/runprocess/RunProcess-Preview.zip)

也可以前往 [GitHub Releases](https://github.com/CaoHaoran-Dev/RunProcess/releases) 下载历史版本。

1. 下载解压
2. 把 `RunProcess.app` 拖进 `Applications` 文件夹

> 应用没公证，第一次打开 macOS 会提示不安全，去设置里的隐私与安全性点仍要打开，不骗你。另外，预览版 会把用户数据存放在 `~/Library/Application Support/RunProcess-Beta/` 目录下，和正式版互不影响。

### 预览版

预览版和正式版并行发布，功能集相同，后续变更会先在预览版出现。它使用独立的数据目录（`RunProcess-Beta`）和更新源，可与正式版并存。

- **下载**：[RunProcess-Preview.zip](https://downloads.caohaoran.dpdns.org/downloads/runprocess/RunProcess-Preview.zip)
- **详细说明**：[关于预览版](About-Preview-Version.zh-Hans.md)

### 每夜构建

预览版还会由 [Night Build 工作流](https://github.com/CaoHaoran-Dev/RunProcess/actions/workflows/nightly.yml) 打包：北京时间每晚 22:00 定时触发，也可手动运行；每次运行会把 `RunProcess-Preview.YYYY.MM.DD.zip`（日期取北京时间）上传到该次运行的 **Artifacts**，下载需要登录 GitHub。

### Homebrew

```bash
brew tap CaoHaoran-Dev/apptap
brew trust CaoHaoran-Dev/apptap
brew install runprocess
```

### 从源码编译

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

产物在 `build/Build/Products/Release/RunProcess.app`。要编译预览版，把 `-scheme RunProcess` 换成 `-scheme "RunProcess Preview"`。需要 Xcode 16.0+。

### 在线体验

访问 GitHub Pages：
[Process WebHub](https://CaoHaoran-Dev.github.io/Process-WebHub/runprocess)

---

## 配置文件

RunProcess 把用户数据存在：
`~/Library/Application Support/RunProcess/`

*(注：Preview/Beta 版的数据目录为 `RunProcess-Beta`)*

```
├── aliases.yml         # 命令别名
├── history.yml         # 命令历史（最多 500 条）
├── paths.yml           # 自定义可执行文件搜索路径
├── workflows.yml       # 多行工作流
├── remote_hosts.yml    # 本机可以控制的远程主机
├── paired_clients.yml  # 允许控制本机的设备
└── remote_access.yml   # 远程权限与违禁词
```

### 迁移

旧的 JSON 文件（`aliases.json`、`history.json`）首次启动会自动迁移。

---

## 技术栈

Swift + SwiftUI，100% AI 生成代码

---

## 贡献

欢迎提 PR 或报 bug！开发环境、代码风格和 PR 指南请先阅读 [贡献指南](CONTRIBUTING.zh-Hans.md)。

- **安全问题**：请不要开公开 issue，请通过 [GitHub Security Advisories](https://github.com/CaoHaoran-Dev/RunProcess/security/advisories/new) 私密报告，详见 [SECURITY.zh-Hans.md](SECURITY.zh-Hans.md)。

---

## 开发故事

AI 写代码，人类提需求，一下午搞定。这就是 2026 年的开发方式。

---

## License

本项目基于 [MIT License](LICENSE.md) 开源。

MIT © 2026 [CaoHaoran-Dev](https://github.com/CaoHaoran-Dev)
