# AGENTS.md

Instructions for AI coding agents working in this repository. Human contributors should start with [CONTRIBUTING.md](CONTRIBUTING.md).

## What this is

Parley is a macOS app (SwiftUI, Swift package, no third-party dependencies) where local AI agent CLIs debate a topic and agree on a result, with the user as moderator. Design and data flow are in [docs/architecture.md](docs/architecture.md).

## Commands

```sh
./scripts/test.sh              # run tests. Use this, not plain `swift test`
./scripts/bundle.sh debug      # build build/Parley.app
swift build                    # quick compile check
```

All three must keep working with the Command Line Tools alone. Do not add anything that needs Xcode.

## Layout

- `Sources/ParleyCore`: engine, models, prompts, storage, agent adapters. No interface code.
- `Sources/Parley`: the SwiftUI app. Shared colors and components are in `Theme.swift`.
- `Tests/ParleyCoreTests`: engine tests with a fake agent, parser and detector tests.
- `docs/adding-an-agent.md`: how to add or verify an agent adapter.

## Rules

1. **Write `@ViewState`, never `@State`.** The `@State` macro plugin ships only with Xcode. See `Sources/Parley/ViewState.swift`.
2. **No new dependencies.** The package has none.
3. **Permissions are a promise.** An agent must never be able to do more than the level the user picked.
   - Map every permission level to explicit CLI flags and settings. Never rely on a CLI's default mode.
   - Do not loosen a deny rule, sandbox setting or `maxPermission` without a test and a note on how it was checked against the real CLI.
   - Do not set `verified: true` for an agent you have not run against the real CLI, including the blocked cases in `docs/adding-an-agent.md`.
4. **Test what you parse.** Code that turns CLI output into events, or a permission level into flags, needs a test in `Tests/ParleyCoreTests`. Keep that logic in static functions so it can be tested without starting a process.
5. **Never use real secrets.** Test against a throwaway folder with made-up values.
6. **Do not touch the user's data.** Debates live in `~/Parley`. When you run the app, set `PARLEY_HOME` to a temporary folder.
7. **Every interface string goes through `L("한국어")` and has an English entry.** Korean is the source language and the key. Add the English to a table in `Sources/ParleyCore/Localization/English+*.swift`. For values use `L("%@ ... %lld", text, number)`, never Swift interpolation inside the key. Do not keep localized text in a `static let`: compute it at use so switching language works. Run `python3 scripts/check-l10n.py` before you finish. Plain words in both languages; in Korean do not join words with the middle dot (`·`) and avoid placeholders like `이(가)`: reword the sentence instead.
8. **Prompts are bilingual.** `Sources/ParleyCore/Prompts.swift` holds the Korean and English text sent to agents side by side. Change both together, with the same meaning.
9. **Repeating animations use `TimelineView`**, not an implicit `repeatForever` animation, which also loops layout changes.
10. **Custom-styled menus use `PillPicker`** (a button with a popover). The system strips custom backgrounds from `Menu` labels.

## Checking your work

- Run `./scripts/test.sh` and `python3 scripts/check-l10n.py` before you finish. Both must pass.
- You cannot click the interface, but you can look at it. Start the built binary with environment hooks and read the PNG it writes:

  ```sh
  PARLEY_HOME=/tmp/parley-dev PARLEY_SNAPSHOT=/tmp/shot PARLEY_WINDOW=1280x800 \
    "$(swift build -c release --show-bin-path)/Parley"
  ```

  Add `PARLEY_LANG=en` or `PARLEY_LANG=ko` to see a language. The window is saved to `/tmp/shot-latest.png` every two seconds. Other hooks (start a debate, open a saved one, pick a theme, open Settings) are listed at the top of `Sources/Parley/DebugHooks.swift`.
- A real debate spends the user's tokens. Use small models and `PARLEY_MAX_ROUNDS=2` unless asked otherwise.
- Stop only the process you started, by its process ID. The user may be running their own copy of the app.

## When you change behavior

- Update `README.md` and `README.ko.md` together. They carry the same content.
- If a permission limit changes, update `SECURITY.md` too.
- Add a line to `CHANGELOG.md` under Unreleased. End it with a full link to its issue, or to the pull request if there is no issue: `([#4](https://github.com/misoboy/parley/issues/4))`. A bare `#4` is not a link in the file, and the release notes are copied from it.

## Releases

The version is the one line in `VERSION`; `scripts/bundle.sh` reads it. Pushing a tag `vX.Y.Z` that matches it runs `.github/workflows/release.yml`, which builds the universal app, makes the DMG and attaches it to the GitHub release with notes taken from that version's section of `CHANGELOG.md`. Do not tag or push a release unless the maintainer asks. To try the packaging locally:

```sh
PARLEY_UNIVERSAL=1 ./scripts/bundle.sh release && ./scripts/make-dmg.sh
./scripts/smoke-test.sh        # starts build/Parley.app and waits for its window
```

The app built on CI is linked against the runner's SDK and can behave differently from a local Command Line Tools build (it once started without a window). Before tagging, download the `dmg` artifact from the CI run on `main` and run `./scripts/smoke-test.sh <path to that Parley.app>`.

## License and origin

The project is GPL-3.0-or-later with additional terms in `NOTICE`. Do not remove or change `LICENSE`, `NOTICE`, the copyright line in `scripts/bundle.sh`, or the "Original project" link. Do not copy code into this repository from sources whose license is not compatible with GPL-3.0.

## Commits and pull requests

- Short imperative subject: "Add Codex adapter", "Fix round counter when unlimited".
- One topic per pull request. Fill in `.github/PULL_REQUEST_TEMPLATE.md`.
- Do not commit `build/`, `.build/` or anything from `~/Parley`.
