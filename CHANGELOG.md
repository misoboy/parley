# Changelog

Notable changes to Parley. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Command-line front end (`ParleyCLI`) for running a debate in a terminal
- Linux CI job: the engine and the command-line front end build and pass the tests outside macOS
- Test coverage report for the engine, with a README badge
- CodeQL analysis in CI

## [0.1.0] - 2026-12-13

First public version.

### Added

- Debates between local AI agents: independent first drafts, then turn-by-turn review until everyone agrees on the same text
- The user as moderator: mediate, rule on an issue, allow more rounds, or wrap up when the agents are stuck
- Pause, stop, resume and interject during a debate
- Final document written by a scribe agent, reviewed by the others, approved or sent back by the user
- Plain-language final document, with implementation detail collected in a closing section
- Automatic detection of installed agents, login state, versions and models
- Adapters for Claude, Antigravity and Ollama (verified), Grok (unverified), Gemini and Codex (unverified, talk only)
- Four permission levels per agent: Talk, Read, Edit, Run. Only one agent per debate may hold Edit or Run
- Work folder with hidden-file patterns for secrets
- Sandboxed command execution for Claude and Antigravity at Run level
- Limited or unlimited rounds
- Token use per agent and per debate
- Dark theme by default, with light and follow-the-system options
- Saved debates under `~/Parley`, with a copy button for the result

[Unreleased]: https://github.com/misoboy/parley/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/misoboy/parley/releases/tag/v0.1.0
