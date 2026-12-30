# Adding or verifying an agent

Parley supports an agent when it has a command-line tool that can take a prompt without a terminal session and print the answer. This page covers both adding a new agent and verifying one that is already listed as unverified (Grok, Gemini, Codex).

## Before you start

Find out how the CLI behaves by hand, in a throwaway folder:

1. **Non-interactive run.** How do you pass a prompt and get output without the interactive screen? Can the prompt come from standard input? Long prompts are safer there than on the command line.
2. **Output format.** Is there a streaming JSON format? What does one line look like for text, for tool use, and for the final result?
3. **Session.** Can a later run continue an earlier conversation? Do you choose the ID or does the CLI assign it?
4. **System instructions.** Is there a flag for them? If not, the rules go at the top of the first prompt.
5. **Limiting tools.** Which flags or settings turn off file reading, file writing, commands and web access? What happens when the agent tries something that is not allowed: does it carry on, stop, or wait for an answer that will never come?
6. **Login check.** Is there a command that tells you whether the user is logged in, without printing private details?
7. **Models.** Is there a command that lists them?

Write down the CLI version you tested. Behavior changes between versions.

## Steps

### 1. Catalog

For a new agent, add a case to `AgentKind` in `Sources/ParleyCore/Models.swift`, then an entry in `AgentCatalog.all` (`Sources/ParleyCore/Adapters/AgentCatalog.swift`):

```swift
AgentSpec(kind: .myagent, label: "My Agent", binaries: ["myagent"], verified: false,
          maxPermission: .talk, staticModels: [],
          installHint: "how to install",
          loginHint: "how to log in")
```

Start with `verified: false` and `maxPermission: .talk`. Raise them only after the checks below pass.

### 2. Detection

In `AgentDetector.detect` (`AgentDetector.swift`), add how to tell whether the agent is logged in and how to list its models. Use exit codes where possible. Do not store or display account details.

### 3. Adapter

Create `Sources/ParleyCore/Adapters/MyAgentAdapter.swift` implementing `AgentAdapter`. The shared helper `AsyncThrowingStream.fromProcess` starts the process and hands you each output line:

```swift
public struct MyAgentAdapter: AgentAdapter {
    public init() {}

    public static func arguments(for request: TurnRequest) -> [String] {
        // map request.model, request.permission, request.cliSessionID to flags
    }

    public static func parse(line: String) -> [AgentEvent] {
        // turn one output line into events
    }

    public func run(_ request: TurnRequest) -> AsyncThrowingStream<AgentEvent, Error> {
        .fromProcess(request, arguments: Self.arguments(for: request), stdin: request.prompt,
                     handle: { line, collected in
            let events = Self.parse(line: line)
            for case .textDelta(let piece) in events { collected += piece }
            return events
        }, finish: { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
    }
}
```

Keep the mapping in static functions so tests can call them. `PlainCLIAdapter.swift` is the smallest example, `ClaudeAdapter.swift` and `AntigravityAdapter.swift` are the complete ones.

Things to handle:

- **Rules.** Pass `request.rules` as system instructions, or put them at the top of the first prompt.
- **Memory.** Resume the CLI's own session with `request.cliSessionID`, emit `.session(id)` if the CLI assigns the ID, or build the prompt from `request.history` if there is no session.
- **Permission.** Map each `Permission` level to explicit flags. Never rely on the CLI's defaults: a default mode may allow far more than Read.
- **Hidden files.** Apply `request.protectedPatterns` to reading, searching, editing and commands. Try a different case (`.ENV`) and a symbolic link too.
- **Web access.** When `request.webAccess` is false, remove every web tool the CLI lets you remove.
- **Denied actions.** If a denied action ends the turn with an empty answer, report it as a failure with a clear message.
- **Usage.** Emit `.usage` if the CLI reports token counts.

Then register the adapter in `DefaultAdapters` (`AgentAdapter.swift`).

### 4. Tests

Add tests in `Tests/ParleyCoreTests/ParserAndDetectorTests.swift`:

- real output lines, copied from a run, parse into the right events
- each permission level produces the expected flags and settings
- model list output parses correctly

### 5. Verify the limits

Run the app against a throwaway folder containing fake secrets (for example a `.env` with made-up values) and check each level you want to offer. An agent should be marked `verified: true`, and `maxPermission` raised, only for the levels where all of these hold:

| Level | Must work | Must be blocked |
|---|---|---|
| Talk | answering | reading files, writing files, commands |
| Read | reading and searching the work folder | reading hidden files, reading outside the folder, writing, commands |
| Edit | changing files in the work folder | editing hidden files, writing outside the folder, commands |
| Run | running commands in the work folder | reading hidden files from a command (`cat .env`, a script that opens it), writing outside the folder, network access from a command |

Also check that a multi-round debate keeps its memory across turns, and that the fake secret values do not appear in the saved `session.json` or `transcript.md`.

If a limit cannot be enforced, say so. Lower `maxPermission`, or explain the gap in the agent's `runNote` so the user sees it when choosing Run, and list it in `SECURITY.md` under known limits.

### 6. Pull request

In the pull request, include the CLI version, which levels you verified, and how you tested the blocked cases. Update the agent table in `README.md` and `README.ko.md`.

## Reporting without writing code

If you only want to tell us how an unverified agent behaves, open an "Agent compatibility" issue with the CLI version, the commands you tried and what they printed. That alone is useful.
