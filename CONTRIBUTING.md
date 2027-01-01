# Contributing to RunProcess

> English · [简体中文](Docs/zh-Hans/CONTRIBUTING.zh-Hans.md) · [繁體中文](Docs/zh-Hant/CONTRIBUTING.zh-Hant.md)

Thanks for helping improve RunProcess. This guide covers reporting issues, submitting pull requests, and what is out of scope.

## Ways to Contribute

- Report bugs or suggest features by opening an issue
- Submit fixes, features, docs, or translations via a pull request

## Before You Start

- Search [existing issues](https://github.com/CaoHaoran-Dev/RunProcess/issues) first; for large changes, open an issue before coding
- Read the [README](README.md) to understand the project's scope

**Out of scope** (intentionally not supported):

- Cloud sync of history or aliases
- Commercialization features (ads, subscriptions, in-app purchases, paid-only features)
- User accounts or usage tracking/telemetry

**Planned but not implemented** — open an issue to discuss design first:

- Plugin system (only reserved contracts and read-only developer inventory exist; loading, installation, and execution are not implemented)
- Command snippets
- Output folding for long results
- Completion notifications for long commands

## Reporting Issues

For a bug, include what you did, what you expected, what happened, and your environment (macOS version, RunProcess version, chip, shell, session mode). Attach crash logs from `~/Library/Logs/DiagnosticReports/RunProcess-*` when relevant, and include the RunProcess Console lines (remote logs are tagged `[Server]`, `[Remote]`, `[Pair]`, or `[Session.execute]`) for remote issues. Redact sensitive paths.

For a feature idea, describe the use case, your proposed solution, and alternatives you considered.

## Development

For architecture, local setup, tests, code style, data formats, and release steps, see [DEVELOPMENT.md](DEVELOPMENT.md).

## Pull Requests

Keep changes small and focused. Before submitting:

- [ ] Builds without warnings; tests pass for both schemes
- [ ] New user-facing strings are localized
- [ ] Storage format changes migrate old data without loss
- [ ] Remote protocol or policy changes note compatibility impact in the PR description

Describe what changed, why (link the issue), and how you tested it. Add screenshots for UI changes and note any breaking changes.

Use a short imperative commit subject; explain the reason in the body if needed.

Maintainers review within a few days. Respond with new commits (no force-push during review); approved PRs are squashed and merged.

## Code of Conduct & Contact

Be civil, disagree about code rather than people, and assume good faith. Report security issues privately via [GitHub Security Advisories](https://github.com/CaoHaoran-Dev/RunProcess/security/advisories/new) (see [SECURITY.md](SECURITY.md)); use [Discussions](https://github.com/CaoHaoran-Dev/RunProcess/discussions) for general questions and [Issues](https://github.com/CaoHaoran-Dev/RunProcess/issues) for bugs.

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE.md).

MIT © 2026 CaoHaoran-Dev
