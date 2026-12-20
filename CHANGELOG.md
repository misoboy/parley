# Changelog

Notable changes to Parley. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Command-line front end (`ParleyCLI`) for running a debate in a terminal
- Linux CI job: the engine and the command-line front end build and pass the tests outside macOS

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
