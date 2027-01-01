# 为 RunProcess 做贡献

> [English](../../CONTRIBUTING.md) · 简体中文 · [繁體中文](../zh-Hant/CONTRIBUTING.zh-Hant.md)

感谢你愿意改进 RunProcess。本文档覆盖 issue 反馈、Pull Request 流程和项目不做什么。

## 你可以做什么

- 报 bug 或提功能建议：开 issue
- 修 bug、加功能、改文档或翻译：提 Pull Request

## 开始之前

- 先搜[已有的 issue](https://github.com/CaoHaoran-Dev/RunProcess/issues)，大改动先开 issue 讨论方向
- 读一遍 [README](../../README.md) 了解项目定位

**不做的事**（有意不支持）：

- 历史或别名的云同步
- 商业化功能（广告、订阅、内购、付费墙）
- 用户账号体系或使用追踪（遥测）

**计划中，尚未实现**——写代码前先开 issue 讨论设计：

- 插件系统（目前仅保留契约与只读开发诊断，不包含加载、安装或执行）
- 命令片段
- 长输出折叠
- 长命令完成通知

## 反馈问题

报 bug 请写清：你做了什么、期望发生什么、实际发生什么，以及环境信息（macOS 版本、RunProcess 版本、芯片、Shell、会话模式）。崩溃时附上 `~/Library/Logs/DiagnosticReports/RunProcess-*` 日志；远程功能问题附上 Console 中相关的 RunProcess 日志（远程日志带有 `[Server]`、`[Remote]`、`[Pair]`、`[Session.execute]` 标签）；敏感路径请自行打码。

提功能建议请描述使用场景、你设想的方案，以及考虑过的替代方案。

## 开发环境

代码结构、本地构建与测试、代码风格、数据格式和发布步骤见 [DEVELOPMENT.zh-Hans.md](DEVELOPMENT.zh-Hans.md)。

## Pull Request

保持改动小而聚焦。提交前：

- [ ] 无警告构建，两个 scheme 的测试都通过
- [ ] 新增的用户可见字符串已本地化
- [ ] 若改存储格式，旧数据可无损迁移
- [ ] 若改远程协议或策略，在 PR 描述中说明兼容性影响

PR 描述请写清改了什么、为什么（关联 issue）、怎么测的；UI 改动配截图，破坏性变更请注明。

提交信息用简短的祈使句标题，正文说明原因即可。

维护者会在几天内 review。请用新 commit 回应反馈（review 期间不要 force-push）；通过后由维护者 squash 合并。

## 行为准则与联系

保持礼貌，对代码不对人，默认善意。安全问题请通过 [GitHub Security Advisories](https://github.com/CaoHaoran-Dev/RunProcess/security/advisories/new) 私密报告（见 [SECURITY.zh-Hans.md](SECURITY.zh-Hans.md)）；一般问题开 [Discussion](https://github.com/CaoHaoran-Dev/RunProcess/discussions)，bug 开 [Issue](https://github.com/CaoHaoran-Dev/RunProcess/issues)。

## 许可证

提交贡献即表示同意你的贡献以 [MIT 许可证](../../LICENSE.md) 授权。

MIT © 2026 CaoHaoran-Dev
