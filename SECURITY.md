# Security

Parley starts AI agent command-line tools on your Mac and can let one of them change files and run commands. Limits on what an agent can do are the most important part of the app, so reports about them are very welcome.

## Reporting a problem

Please do **not** open a public issue for a security problem.

Use GitHub's private vulnerability reporting: on the repository page, open the **Security** tab and choose **Report a vulnerability**. Include:

- What an agent was able to do that its permission level should not allow
- The agent CLI and its version, and the macOS version
- The permission level and whether a work folder was set
- Steps to reproduce, using a throwaway folder with fake secrets

You should get a first reply within a week. Please give us a reasonable time to fix the problem before making it public.

## What counts

- An agent reading a file that the hidden-file patterns should block
- An agent writing outside the work folder
- An agent running commands, or reaching the network from a command, at a level that should not allow it
- An agent at Talk or Read level changing files
- Secrets from a work folder ending up in a saved transcript when they should have been hidden
- Anything that makes Parley run an agent with looser settings than the level shown on screen

## Known limits

These are documented behavior, not vulnerabilities. Improvements are still welcome as normal issues or pull requests.

- **Antigravity at Run level** can read files outside the work folder through a command. Only a few well-known locations such as `~/.ssh`, `~/.aws` and `~/.kube` are denied.
- **Antigravity at Talk level** still has its web search tool.
- **Grok, Gemini and Codex** adapters have not been verified against the real CLIs. Grok's limits follow its documentation only.
- An agent with Edit or Run permission can change any non-hidden file inside the work folder, including code that a running service uses.
- Hidden-file matching works on file names. A secret stored in a file with an ordinary name is not hidden.
- Limits were tested with Claude Code 2.1.346 and Antigravity 1.5.30. Parley depends on those tools' own permission and sandbox features, and a CLI update can change how they behave.
- Agents send what they read to their own services, as they do when you use them directly.

## Supported versions

Parley is pre-1.0. Fixes go into `main` only.
