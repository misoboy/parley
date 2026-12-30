# Architecture

Parley is a Swift package with no third-party dependencies. On macOS it builds the SwiftUI app; on every platform it builds the engine and the command-line front end.

```
Sources/
  ParleyCore/            engine and everything it needs; no interface code
    Models.swift         Session, Participant, Message, Verdict, Permission
    DebateEngine.swift   runs the rounds, decides consensus and deadlock
    Prompts.swift        the rules agents follow and the final document template
    VerdictParser.swift  reads the verdict block at the end of each turn
    SessionStore.swift   saves a debate as a folder
    AppSettings.swift    user settings
    WorkspaceScan.swift  finds hidden files and lists the work folder
    ProcessRunner.swift  starts a CLI and streams its output line by line
    Adapters/
      AgentAdapter.swift    the protocol every agent implements
      AgentCatalog.swift    the list of known agents
      AgentDetector.swift   finds installed agents, login state, models
      ClaudeAdapter.swift, AntigravityAdapter.swift, GrokAdapter.swift,
      OllamaAdapter.swift, PlainCLIAdapter.swift
  ParleyCLI/             command-line front end (macOS, Linux; Windows untested)
    ParleyCLI.swift      starts a debate, prints turns, asks the moderator
  Parley/                the SwiftUI app (macOS only)
    ParleyApp.swift      window, sidebar
    AppModel.swift       app state shared by the views
    Theme.swift          colors, avatars, cards, buttons, small shared views
    Views/               TopicBar, AgentStrip, TranscriptView, ProposalPanel,
                         BottomBar, SettingsView
    DebugHooks.swift     environment-variable hooks for development
Tests/ParleyCoreTests/   engine tests with a fake agent; parser and detector tests
```

## How a debate runs

`DebateEngine` owns one `Session` and moves it through phases.

1. **Round 1.** Every participant gets the topic and writes a draft in parallel, without seeing the others.
2. **Round 2 onward.** Participants speak in order. Each receives only what was said since their last turn.
3. **Verdict.** Every turn must end with a fenced block:

   ````
   ```verdict
   {"status": "propose|agree|object", "proposal": "full text", "open_issues": ["..."]}
   ```
   ````

   `VerdictParser` reads it. If it is missing, the engine asks once more for just the block.
4. **Consensus.** When every participant's latest verdict is `agree` on the current proposal, the debate has consensus.
5. **Deadlock.** If the round limit is reached, or the same open issue repeats, the engine sets the phase to `needsUser` and waits. The user can mediate (give direction and continue), rule (a binding decision recorded in the session), continue, or finish. A round limit of `0` means unlimited.
6. **Final document.** The scribe writes the document from the agreed proposal, rulings and open issues. The other participants review it once, the scribe revises once, and the user approves or asks for changes.

With one participant there is no debate: the user and the agent refine the proposal together.

## Adapters

An adapter turns one turn request into a stream of events.

```swift
public protocol AgentAdapter: Sendable {
    func run(_ request: TurnRequest) -> AsyncThrowingStream<AgentEvent, Error>
}
```

`TurnRequest` carries the prompt, the debate rules, the permission level, the work folder, the hidden-file patterns and the CLI session ID. `AgentEvent` is one of:

| Event | Meaning |
|---|---|
| `.textDelta` | a piece of streamed text |
| `.activity` | a progress label, such as which file is being read |
| `.finished` | the final text of the turn |
| `.usage` | tokens used in this turn |
| `.session` | a conversation ID assigned by the agent, to resume next turn |

Adapters keep their logic in static functions (`arguments(for:)`, `parse(line:)`, `settings(for:)`) so tests can check them without starting a process.

How an agent remembers earlier turns differs:

- **Claude** resumes its own session by ID, so only new messages are sent.
- **Antigravity** assigns a conversation ID on the first turn, reported with `.session`.
- **Ollama, Gemini, Codex** have no session, so the engine passes the earlier turns in `history`.

## Permissions

`Permission` has four levels: `talk`, `read`, `edit`, `run`. Each adapter maps a level to that CLI's own flags and settings. Two rules sit above the adapters:

- **One pen.** Only one participant may hold `edit` or `run`. The engine demotes the previous holder to `read`.
- **Catalog ceiling.** `AgentSpec.maxPermission` caps what the interface offers for an agent. Unverified agents stay at `talk`.

Hidden files are handled by `WorkspaceScan`, which finds the files in the work folder that match the user's patterns. Adapters then deny them in whatever form the CLI understands: deny rules for tools, and sandbox read denials for commands. Antigravity's rules compare path text and miss a name that differs only in case, so at Read and Edit `KernelSandbox` also runs it inside a macOS sandbox. At Run it has to create its own sandbox, so its file tools are denied and it works through sandboxed commands.

`Participant.webAccess` removes the web tools from the adapters' flags. `SafeLink` keeps only web links in agent text.

## Languages

Korean is the source language. Interface strings are written as `L("한국어")` and looked up in the English tables under `Sources/ParleyCore/Localization/` when the app language is English. `Localizer.language` holds the current language; `AppModel` sets it from Settings, and the root view is rebuilt when it changes.

A debate records its language in `Session.language` when it starts. `Prompts.swift` keeps Korean and English text side by side and picks by that value, so the agents debate and write the result in the debate's language even if the interface language changes later.

## Storage

A debate is a folder under `~/Parley` (or `PARLEY_HOME`):

- `session.json`: the full session, enough to reopen and continue
- `transcript.md`: the debate as readable text
- `result.md`: the approved final document

Settings are in `~/Library/Application Support/Parley/settings.json`.

## Interface notes

- Views read the engine's session directly. `AppModel` holds the current engine, detection results and settings.
- Build with the Command Line Tools alone must keep working, so use `@ViewState` instead of `@State` (see `ViewState.swift`).
- For animations that repeat forever, draw with `TimelineView` instead of an implicit repeating animation. A repeating implicit animation also loops layout changes, which makes indicators slide around when the layout changes.
- Custom-styled menus use a button with a popover (`PillPicker`), because the system strips custom backgrounds from `Menu` labels.
