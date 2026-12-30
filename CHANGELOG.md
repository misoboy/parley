# Changelog

Notable changes to Parley. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.2.2] - 2026-12-30

### Security

- Antigravity could read and change hidden files when it used a different letter case, such as `.ENV` for `.env`. At Read and Edit it now runs inside a macOS sandbox that blocks the file itself. At Run its file tools are off and it works through sandboxed commands ([#4](https://github.com/misoboy/parley/issues/4))
- Links in agent text open only web addresses. Links to local files and other apps are shown as plain text ([#7](https://github.com/misoboy/parley/issues/7))
- Codex is blocked until its limits are verified, because it may read files even at Talk ([#8](https://github.com/misoboy/parley/issues/8))
- Hidden-file patterns with parentheses were ignored for Claude and Grok ([#5](https://github.com/misoboy/parley/issues/5))
- Antigravity at Run stops with a message when the work folder is too large to check for hidden files ([#6](https://github.com/misoboy/parley/issues/6))
- Debate folders can be read only by your own user account ([#9](https://github.com/misoboy/parley/issues/9))
- More key files are hidden by default: `id_ecdsa*`, `id_dsa*`, `.envrc`, `*.p8`, `*.ppk`, `.pgpass`, `.htpasswd`, `*.tfstate`, `*.kdbx`. If you changed the list, add the ones you need in Settings ([#11](https://github.com/misoboy/parley/issues/11))

### Changed

- The notes for Claude's Run level now say that commands can read files outside the work folder ([#10](https://github.com/misoboy/parley/issues/10))

### Added

- Web access switch for each agent, in the permission menu. It is on by default ([#12](https://github.com/misoboy/parley/issues/12))
- Command-line front end (`ParleyCLI`) for running a debate in a terminal ([#1](https://github.com/misoboy/parley/issues/1), [#3](https://github.com/misoboy/parley/pull/3) by [flaviomartil](https://github.com/flaviomartil))
- Linux CI job: the engine and the command-line front end build and pass the tests outside macOS ([#1](https://github.com/misoboy/parley/issues/1), [#3](https://github.com/misoboy/parley/pull/3) by [flaviomartil](https://github.com/flaviomartil))

## [0.2.1] - 2026-12-29

### Fixed

- The last part of an agent's output or error message could be lost when its process ended
- Checking for installed agents could wait past its time limit when a program left a child running, or never finish
- The app could quit when an agent stopped before reading its whole prompt. The agent's error is shown instead

## [0.2.0] - 2026-12-13

### Added

- English interface and English debates, alongside Korean. Follows the system language or a fixed choice in Settings. A debate keeps the language it started in
- Downloadable DMG for Apple silicon and Intel, built from the tagged source by a release workflow, with a SHA-256 checksum
- Test coverage report for the engine, with a README badge
- CodeQL analysis in CI

### Changed

- The version number now lives in the `VERSION` file and is read by the build script
- The app no longer restores saved window state at launch and always opens its main window. Window size and position are still remembered

### Fixed

- An app built against the macOS 15 SDK or later, as the release build is, could start without any window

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

[Unreleased]: https://github.com/misoboy/parley/compare/v0.2.1...HEAD
[0.2.1]: https://github.com/misoboy/parley/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/misoboy/parley/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/misoboy/parley/releases/tag/v0.1.0
