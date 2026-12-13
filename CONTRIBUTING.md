# Contributing to Parley

[한국어](CONTRIBUTING.ko.md)

Thank you for looking. Parley is young, so small fixes, bug reports and "I tried it with agent X and this happened" notes are all useful. Issues and pull requests are welcome in English or Korean.

## Ways to help

- **Verify an agent.** Grok, Gemini and Codex adapters have not been run against the real CLIs. If you have one installed, try it and report what works. See [docs/adding-an-agent.md](docs/adding-an-agent.md).
- **Report a compatibility break.** Agent CLIs change their flags and output often. If an update breaks Parley, open an "Agent compatibility" issue with the CLI version.
- **Add a language or improve a translation.** Korean and English are built in. The English lives in `Sources/ParleyCore/Localization/`.
- **Fix a bug or improve the interface.** Issues labeled `good first issue` are small and self-contained.
- **Improve the debate itself.** The rules the agents follow are in `Sources/ParleyCore/Prompts.swift`.

Before starting something large, open an issue first so we can agree on the direction.

## Set up

You need macOS 14 or later and a Swift 6 toolchain. Xcode is optional: the Command Line Tools are enough.

```sh
git clone https://github.com/misoboy/parley.git
cd parley
./scripts/test.sh            # run the tests
./scripts/bundle.sh debug    # build build/Parley.app
open build/Parley.app
```

Use `./scripts/test.sh` instead of plain `swift test`. Without Xcode, the test macros need a plugin path that the script adds for you.

## Project layout

| Path | What is in it |
|---|---|
| `Sources/ParleyCore` | Models, agent detection, adapters, the debate engine, prompts, storage. No interface code. |
| `Sources/Parley` | The SwiftUI app. Colors, avatars, cards and buttons live in `Theme.swift`. |
| `Tests/ParleyCoreTests` | Engine tests with a fake agent, plus parser and detector tests. |
| `scripts/` | `bundle.sh` builds the app, `test.sh` runs tests, `make-icon.swift` draws the icon. |
| `docs/` | Architecture and the guide to adding an agent. |

More detail is in [docs/architecture.md](docs/architecture.md).

## Working on the app without touching your own debates

Environment variables let you start a debate, capture the window and keep test data separate. They only do something when set.

```sh
PARLEY_HOME=/tmp/parley-dev \
PARLEY_AUTOSTART="A topic" \
PARLEY_AGENTS="claude:haiku,ollama" \
PARLEY_MAX_ROUNDS=2 \
PARLEY_SNAPSHOT=/tmp/shot \
  build/Parley.app/Contents/MacOS/Parley
```

- `PARLEY_HOME` moves debate storage away from `~/Parley`.
- `PARLEY_SNAPSHOT` saves the window as PNG files every two seconds, so you can check the interface without screen recording permission.
- `./scripts/record-demo.sh` records a real debate and rebuilds the animated image in the README (needs `ffmpeg`).
- The full list is at the top of `Sources/Parley/DebugHooks.swift`.

## Making a change

1. Fork the repository and create a branch from `main`.
2. Keep the change focused. One pull request per topic.
3. Add or update tests for engine, parser and adapter changes. Anything that turns CLI output into events, or a permission level into CLI flags, should have a test.
4. Run `./scripts/test.sh` and `python3 scripts/check-l10n.py`. Both must pass. To see which lines the tests reach, run `./scripts/test.sh --enable-code-coverage` and then `python3 scripts/coverage.py "$(swift test --show-codecov-path)"`.
5. For interface changes, attach a before and after screenshot.
6. Open the pull request and fill in the template.

### Code style

- Follow the code around you. There is no formatter configured.
- Write `@ViewState` instead of `@State`. The `@State` macro plugin ships only with Xcode, and Parley must build with the Command Line Tools alone (`Sources/Parley/ViewState.swift`).
- Comments explain why, not what. Existing comments are in Korean. New ones may be in Korean or English.
- No third-party dependencies without discussion first. The package has none today.

### Interface text

- Korean is the source language. Write a string as `L("한국어")` and add its English to a table in `Sources/ParleyCore/Localization/English+*.swift`. Use plain words a non-developer understands, in both languages.
- For values, write `L("%@ 모델", name)` with `%@` for text and `%lld` for whole numbers. Do not put Swift interpolation inside the key.
- `python3 scripts/check-l10n.py` lists strings that are not wrapped or have no English. CI runs it.
- The text sent to agents (`Prompts.swift`) is kept in Korean and English side by side. Change both together.
- Do not use the middle dot (`·`) to join words. Use a comma or "와/과".

### Changes that touch permissions or the sandbox

Parley's promise is that an agent can do no more than the level the user picked. If your change affects the flags or settings passed to an agent CLI:

- Say in the pull request how you tested it against the real CLI, and with which version.
- Test the negative cases: reading a hidden file, writing outside the work folder, network access from a command.
- Never test with real secrets. Use a throwaway folder with fake keys.
- If you cannot verify a limit, keep the agent's `verified` flag `false` and its `maxPermission` conservative.

## Commit messages

Short and descriptive, in the imperative: "Add Codex adapter", "Fix round counter when unlimited". Reference the issue number when there is one.

## Reporting bugs

Use the bug report template. The most useful details are the macOS version, the agent CLI and its version, the permission level, and what you expected to happen. Remove anything private from logs and transcripts before posting.

## Security problems

Do not open a public issue for a security problem. See [SECURITY.md](SECURITY.md).

## Conduct

By taking part you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## License

Contributions are licensed under [GPL-3.0-or-later](LICENSE) with the additional terms in [NOTICE](NOTICE), the same as the project. You keep the copyright to what you contribute.
