# Parley

[한국어](README.ko.md)

[![CI](https://github.com/misoboy/parley/actions/workflows/ci.yml/badge.svg)](https://github.com/misoboy/parley/actions/workflows/ci.yml)
[![CodeQL](https://github.com/misoboy/parley/actions/workflows/codeql.yml/badge.svg)](https://github.com/misoboy/parley/actions/workflows/codeql.yml)
[![CodeFactor](https://www.codefactor.io/repository/github/misoboy/parley/badge)](https://www.codefactor.io/repository/github/misoboy/parley)
[![Engine coverage](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fmisoboy%2Fparley%2Fbadges%2Fcoverage.json)](https://github.com/misoboy/parley/actions/workflows/ci.yml)
[![License: GPL v3](https://img.shields.io/badge/license-GPL--3.0-blue.svg)](LICENSE)
![Platform: macOS 14+](https://img.shields.io/badge/platform-macOS%2014%2B-lightgrey.svg)
![Swift 6](https://img.shields.io/badge/Swift-6-orange.svg)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)

A macOS app where the AI agents installed on your Mac debate a topic and work out a polished result together. They check and correct each other's drafts until they agree, and you sit in as the moderator: step in when they get stuck, or make the call yourself.

![Two agents debating in Parley until they agree on a result](docs/images/demo-en.gif)

*A real debate between Claude and Antigravity, sped up.*

> **Status: early and experimental.** It has been built and used on one machine so far. Expect rough edges, and read [Safety](#safety) before giving an agent edit or run permission.

## Why

One model's answer is a first draft. Parley puts two or more agents on the same question, has them review each other's work, and only stops when everyone agrees on the same text, or when you decide. The output is a document you can use: a conclusion, the plan or deliverable itself, the reasoning, the risks, and what is still disputed.

Parley runs the agent command-line tools you already have and are logged in to. It has no accounts or API keys of its own.

## Requirements

- macOS 14 or later, on Apple silicon or Intel
- At least one supported agent CLI, installed and logged in

## Download

Get `Parley-x.y.z.dmg` from the [latest release](https://github.com/misoboy/parley/releases/latest), open it and drag Parley into Applications.

### First open

Parley is not signed with a paid Apple developer certificate, so macOS blocks it the first time you open it. You allow it once:

1. Open Parley. macOS says it cannot be opened. Click **Done**.
2. Open **System Settings**, go to **Privacy & Security**, scroll down and click **Open Anyway** next to the Parley message.
3. Confirm with your password or Touch ID.

Or run this in Terminal and then open Parley normally. Use it too if macOS says the app is damaged:

```sh
xattr -dr com.apple.quarantine /Applications/Parley.app
```

Each release has a `.sha256` file next to the DMG. Check your download with `shasum -a 256 -c Parley-x.y.z.dmg.sha256`. The DMG is built from the tagged source by [a public workflow](.github/workflows/release.yml), not on anyone's own machine.

## Build from source

You need a Swift 6 toolchain: Xcode 16 or later, or just the Command Line Tools (`xcode-select --install`). It takes about a minute.

```sh
git clone https://github.com/misoboy/parley.git
cd parley
./scripts/bundle.sh        # creates build/Parley.app
open build/Parley.app
```

An app you build yourself opens without the first-open step. Run the tests with `./scripts/test.sh`.

### Command-line front end

`ParleyCLI` runs a debate in a terminal without the SwiftUI app. It builds and runs on macOS and Linux with a Swift 6 toolchain (Windows is not yet tested).

```sh
swift build
swift run ParleyCLI --list-agents
swift run ParleyCLI --topic "Which database should we pick?" --agent claude --agent ollama:gemma --rounds 4
```

Repeat `--agent <name[:model]>` to add participants. Use `--rounds 0` for unlimited rounds, `--folder` for a working directory, `--home` for debate storage, `--no-web` to turn web access off, and `--language ko|en` to override the interface language. During a debate, press Enter to continue or type `moderate <text>`, `rule <text>`, `finish`, or `stop` (Korean commands are also accepted). It uses the protected file patterns, default models and permissions, and command paths you set in the app.

## How a debate works

1. Type a topic and start. One available agent is added for you. Add more with `+`.
2. Round 1: every agent writes a draft at the same time, without seeing the others.
3. Round 2 onward: agents take turns checking and revising the current draft. Each turn ends with a verdict: `propose`, `agree` or `object`.
4. When everyone agrees on the same text, that is consensus.
5. If the round limit is reached, or the same issue keeps coming back, Parley calls you. You can mediate, rule on the issue, allow more rounds, or wrap up.
6. One agent, the scribe, writes the final document. The others check it once, and you approve it or ask for changes.

You can pause, stop, resume and interject at any time. With a single agent, Parley becomes a back-and-forth between you and that agent. Each agent's token use is shown on its card.

The final document is written in plain language for the moderator. File names, code names and other implementation detail go in a "technical details" section at the end.

## Supported agents

| Agent | Status | Permissions available |
|---|---|---|
| Claude (`claude`) | Verified | Talk, Read, Edit, Run |
| Antigravity (`agy`) | Verified | Talk, Read, Edit, Run |
| Ollama | Verified | Talk |
| Grok (`grok`) | Written from documentation, not verified | Talk, Read, Edit, Run |
| Gemini (`gemini`) | Not verified | Talk |
| Codex (`codex`) | Blocked until its limits are verified | None |

"Verified" means the adapter was run against the real CLI and its permission limits were tested. Parley detects which agents are installed, whether they are logged in, their version and their models. Helping to verify the unverified ones is the most useful contribution right now. See [Adding an agent](docs/adding-an-agent.md).

## Permissions

You choose a permission level for each agent.

| Level | What the agent can do |
|---|---|
| Talk | No tools |
| Read (default) | Web access, and reading and searching the work folder |
| Edit | Read, plus changing files in the work folder |
| Run | Edit, plus running commands in the work folder |

Only one agent per debate can hold Edit or Run. Giving it to another agent drops the previous holder back to Read. The others review what that agent did.

### Web access

From Read up, an agent can search the web and open pages. Instructions hidden in a file or a page could trick it into sending what it read to a web address, so turn **Web access** off in the permission menu when the work folder is sensitive. Antigravity's own search cannot be turned off; the switch only stops it from opening pages.

### Work folder

Pick a work folder and the agents read its code and documents and argue from them.

- Reading is limited to that folder.
- Files that look like secrets (`.env`, `*.pem`, `*.key`, `*secret*`, `*credential*` and so on) are hidden from reading, searching, editing and commands. You can change the list in Settings.
- Agents that cannot read the folder judge from what the others quote.

## Safety

Parley starts agent CLIs on your machine and, if you allow it, lets one of them change files and run commands. Please read this before using Edit or Run.

- **Claude, Run level**: commands run inside Claude Code's sandbox. Writing outside the work folder, reading hidden files in it, and network access from commands are blocked. Commands that need the network, such as package installs, will fail. **Reading files outside the folder through a command is not fully blocked**: only a few well-known locations such as `~/.ssh` are denied.
- **Antigravity, Run level**: commands run inside its terminal sandbox. Writing outside the work folder and the temporary folders, and network access, are blocked, and hidden files in the folder cannot be read. **Reading files outside the folder through a command is not fully blocked**: only a few well-known locations such as `~/.ssh` are denied.
- **Grok**: the adapter follows the documentation but has not been run. Do not use it on a folder that holds keys.
- The sandbox does not stop an agent from changing code inside the work folder. If the folder belongs to a live service, work on a copy.
- These limits were tested with specific CLI versions (Claude Code 2.1.358, Antigravity 1.6.4). A CLI update can change them.

To report a security problem, see [SECURITY.md](SECURITY.md).

## Languages

The interface and the debate itself are available in English and Korean. Parley follows your Mac's language, and you can fix it in Settings. A debate keeps the language it was started in: the agents argue and write the final document in that language.

## Themes

Parley is dark by default. Switch to light, or follow the system appearance, from the button at the top of the sidebar or in Settings.

![Parley in the light theme](docs/images/light-en.png)

## Where things are stored

- Debates: `~/Parley/<date-topic>/` with `result.md`, `transcript.md` and `session.json`
- Settings: `~/Library/Application Support/Parley/settings.json`

Nothing is sent anywhere by Parley itself. The agents talk to their own services as they normally do.

## Known limits

- The SwiftUI app is macOS only; the engine and `ParleyCLI` also build on Linux. See the roadmap for Windows.
- The download is not signed or notarized by Apple, so the first open takes an extra step. See [First open](#first-open).
- The Intel build has only been run under Rosetta so far, not on an Intel Mac.
- Long debates on large folders use a lot of tokens. The token count is on every card.

## Roadmap

- Verify the Grok, Gemini and Codex adapters
- More interface languages (Korean and English are built in)
- Register an agent that is not on the built-in list
- Show reviewers the diff made by the agent with Edit permission
- Hand the agreed result to an agent to carry out
- Signed, notarized release

### Windows and Linux

The app is macOS only today. Support for Windows and Linux is a long-term goal, and help is wanted, especially from people who can test on those systems.

1. **Separate the engine from the app.** The debate engine (`ParleyCore`) and `ParleyCLI` build and pass tests on macOS and Linux (checked by CI). Windows support is still open.
2. **Build an interface for Windows on top of that engine.** The current interface is SwiftUI and cannot be reused there. Which technology to use is open for discussion.

Two things to know before starting. The engine has not been built on Windows yet, so expect some porting work. And the Run permission relies on each agent CLI's sandbox, which may behave differently outside macOS, so a new platform should start with Talk and Read only until its limits are verified.

## Contributing

Contributions are welcome, in English or Korean. Start with [CONTRIBUTING.md](CONTRIBUTING.md). The code layout is in [docs/architecture.md](docs/architecture.md).

## License

[GPL-3.0-or-later](LICENSE). You can use, change and share Parley, and a changed version must be shared under the same license with its source.

Parley was created by [misoboy](https://github.com/misoboy), and this repository is the original project. Under the additional terms in [NOTICE](NOTICE):

- Keep the copyright and "Original project" notices in every copy and modified version.
- Mark a modified version as modified, say it is based on Parley, and link back here. Do not present it as the original.
- Use a different name and icon for a modified version. The name "Parley" and its icon are not licensed for that.
