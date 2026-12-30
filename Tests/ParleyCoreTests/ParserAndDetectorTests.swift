import Foundation
import Testing
@testable import ParleyCore

@Suite struct VerdictParserTests {
    @Test func 판정_블록을_본문에서_떼어_낸다() {
        let raw = "본문이다.\n\n```verdict\n{\"status\": \"propose\", \"proposal\": \"1분기 MAU 1만\\n유지율 30%\", \"open_issues\": []}\n```"
        let result = VerdictParser.parse(raw)
        #expect(result.display == "본문이다.")
        #expect(result.verdict?.status == .propose)
        #expect(result.verdict?.proposal == "1분기 MAU 1만\n유지율 30%")
    }

    @Test func 문자열_안에_줄바꿈이_들어가_JSON이_깨져도_읽는다() {
        let raw = "본문\n```verdict\n{\"status\": \"propose\", \"proposal\": \"첫 줄\n둘째 줄\", \"open_issues\": [\"비용\", \"일정\"]}\n```"
        let result = VerdictParser.parse(raw)
        #expect(result.verdict?.status == .propose)
        #expect(result.verdict?.proposal == "첫 줄\n둘째 줄")
        #expect(result.verdict?.openIssues == ["비용", "일정"])
    }

    @Test func json_블록이나_맨_JSON도_받아_준다() {
        let fenced = VerdictParser.parse("동의한다\n```json\n{\"status\":\"agree\"}\n```")
        #expect(fenced.verdict?.status == .agree)
        #expect(fenced.display == "동의한다")

        let bare = VerdictParser.parse("안 된다\n{\"status\": \"object\", \"open_issues\": [\"범위\"]}")
        #expect(bare.verdict?.status == .object)
        #expect(bare.verdict?.openIssues == ["범위"])
        #expect(bare.display == "안 된다")
    }

    @Test func 블록이_글_중간에_있어도_빈_줄이_겹치지_않는다() {
        let raw = "앞 문단\n\n```verdict\n{\"status\":\"agree\"}\n```\n\n뒤 문단"
        #expect(VerdictParser.parse(raw).display == "앞 문단\n\n뒤 문단")
    }

    @Test func 판정이_없으면_nil이고_본문은_그대로다() {
        let result = VerdictParser.parse("  그냥 말  ")
        #expect(result.verdict == nil)
        #expect(result.display == "그냥 말")
    }

    @Test func disagree는_동의가_아니다() {
        #expect(VerdictParser.status(from: "disagree") == .object)
        #expect(VerdictParser.status(from: "Agree") == .agree)
        #expect(VerdictParser.status(from: "propose | agree") == .agree)
    }

    @Test func 스트리밍_중에는_판정_블록을_감춘다() {
        #expect(VerdictParser.streamingDisplay("본문\n\n```verdict\n{\"sta") == "본문")
        #expect(VerdictParser.streamingDisplay("본문 중") == "본문 중")
    }
}

@Suite struct AdapterFormatTests {
    @Test func claude_스트림_줄을_해석한다() {
        let delta = #"{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"나"}},"parent_tool_use_id":null}"#
        #expect(ClaudeAdapter.parse(line: delta) == .delta("나"))
        let tool = #"{"type":"stream_event","event":{"type":"content_block_start","index":1,"content_block":{"type":"tool_use","name":"Read"}},"parent_tool_use_id":null}"#
        #expect(ClaudeAdapter.parse(line: tool) == .tool("Read"))
        let result = #"{"type":"result","subtype":"success","is_error":false,"result":"끝"}"#
        #expect(ClaudeAdapter.parse(line: result) == .result(text: "끝", isError: false))
        #expect(ClaudeAdapter.parse(line: #"{"type":"system","subtype":"init"}"#) == nil)
        #expect(ClaudeAdapter.parse(line: "깨진 줄") == nil)
    }

    @Test func claude_권한이_옵션으로_옮겨진다() {
        func tools(_ permission: Permission) -> String {
            let args = ClaudeAdapter.arguments(for: TurnRequest(kind: .claude, permission: permission, prompt: "x"))
            return args[args.firstIndex(of: "--tools")! + 1]
        }
        #expect(tools(.talk) == "")
        // 웹 검색은 읽기부터 늘 들어 있다.
        #expect(tools(.read) == "Read,Glob,Grep,WebSearch,WebFetch")
        #expect(tools(.edit).contains("Edit"))
        // 샌드박스 설정 없이는 어떤 단계에서도 명령 실행 도구를 주지 않는다.
        for permission in Permission.allCases {
            let args = ClaudeAdapter.arguments(for: TurnRequest(kind: .claude, permission: permission, prompt: "x"))
            #expect(!args.joined(separator: " ").contains("Bash"))
            #expect(args.contains("--restricted"))
        }
    }

    @Test func claude_실행_단계는_샌드박스_설정과_함께만_명령_도구를_준다() throws {
        let folder = URL(fileURLWithPath: "/tmp/parley-demo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var request = TurnRequest(kind: .claude, permission: .run, prompt: "x", cwd: folder)
        request.protectedPatterns = [".env", "*.pem"]
        let args = ClaudeAdapter.arguments(for: request, sandboxSettingsPath: "/tmp/s.json")
        #expect(args[args.firstIndex(of: "--tools")! + 1].hasSuffix(",Bash"))
        #expect(args[args.firstIndex(of: "--settings")! + 1] == "/tmp/s.json")
        // 명령은 허용 목록으로 미리 풀어 주지 않는다. 샌드박스 안에서 도는 것만 설정이 허용한다.
        #expect(!args[args.firstIndex(of: "--allowedTools")! + 1].contains("Bash"))
        // 편집 단계에는 샌드박스 설정이 있어도 명령 도구가 없다.
        request.permission = .edit
        #expect(!ClaudeAdapter.arguments(for: request, sandboxSettingsPath: "/tmp/s.json").joined().contains("Bash"))

        request.permission = .run
        let object = try JSONSerialization.jsonObject(with: ClaudeAdapter.sandboxSettings(for: request)) as? [String: Any]
        let sandbox = try #require(object?["sandbox"] as? [String: Any])
        #expect(sandbox["enabled"] as? Bool == true)
        #expect(sandbox["allowUnsandboxedCommands"] as? Bool == false)
        let denyRead = try #require((sandbox["filesystem"] as? [String: Any])?["denyRead"] as? [String])
        // 샌드박스는 심볼릭 링크를 푼 실제 경로로 비교한다 (macOS에서는 /tmp 가 /private/tmp).
        let root = WorkspaceScan.realPath(folder)
        #expect(denyRead.contains("\(root)/**/.env"))
        #expect(denyRead.contains("\(root)/**/*.pem"))
        #expect(denyRead.contains("~/.ssh"))
        let network = try #require(sandbox["network"] as? [String: Any])
        #expect((network["allowedDomains"] as? [String])?.isEmpty == true)
    }

    @Test func 토큰_사용량을_읽고_더한다() {
        let result = #"{"type":"result","is_error":false,"result":"끝","total_cost_usd":0.5,"usage":{"input_tokens":2,"cache_creation_input_tokens":100,"cache_read_input_tokens":1000,"output_tokens":40}}"#
        let claude = ClaudeAdapter.parseUsage(line: result)
        #expect(claude == TokenUsage(input: 1102, output: 40, cached: 1000, costUSD: 0.5))
        #expect(ClaudeAdapter.parseUsage(line: #"{"type":"stream_event"}"#) == nil)
        let ollama = OllamaAdapter.parseUsage(line: #"{"done":true,"prompt_eval_count":300,"eval_count":25}"#)
        #expect(ollama == TokenUsage(input: 300, output: 25))
        #expect(OllamaAdapter.parseUsage(line: #"{"done":false,"message":{"content":"조각"}}"#) == nil)
        let sum = claude! + ollama!
        #expect(sum.total == 1467 && sum.turns == 2 && sum.costUSD == 0.5)
    }

    @Test func 예전_권한_이름은_읽기로_읽는다() throws {
        let decoded = try JSONDecoder().decode([Permission].self, from: Data(#"["readWeb","read","edit","run","talk","뭔가"]"#.utf8))
        #expect(decoded == [.read, .read, .edit, .run, .talk, .talk])
    }

    @Test func antigravity_스트림을_읽는다() {
        let initLine = #"{"event":"init","conversation_id":"d7726195","init":{"model":"gemini-4-carbon-low","tools":["view_file"]}}"#
        #expect(AntigravityAdapter.parse(line: initLine) == .conversation("d7726195"))
        let user = #"{"event":"step_update","step_update":{"conversation_id":"d7726195","step_index":0,"state":"DONE","step_type":"user_input"}}"#
        #expect(AntigravityAdapter.parse(line: user) == nil)
        let delta = #"{"event":"step_update","step_update":{"step_index":1,"state":"ACTIVE","step_type":"agent_response","text_delta":"안녕하세"}}"#
        #expect(AntigravityAdapter.parse(line: delta) == .delta("안녕하세"))
        let result = #"{"event":"result","result":{"conversation_id":"d7726195","status":"SUCCESS","response":"안녕하세요","usage":{"input_tokens":9808,"output_tokens":10,"thinking_tokens":5,"cache_read_tokens":100,"total_tokens":9823}}}"#
        #expect(AntigravityAdapter.parse(line: result)
                == .result(text: "안녕하세요", ok: true, usage: TokenUsage(input: 9908, output: 15, cached: 100)))

        // 허락이 필요한 도구가 자동 거부되면 답이 빈 채로 "성공"으로 끝난다. 실패로 다룬다.
        let denied = #"{"event":"result","result":{"status":"SUCCESS","response":"","denied_actions":[{"action":"read_file","display_name":"ReadFile"}]}}"#
        guard case .result(let message, let ok, _)? = AntigravityAdapter.parse(line: denied) else {
            Issue.record("거부 결과를 읽지 못함"); return
        }
        #expect(!ok && message.contains("ReadFile"))
        let failed = #"{"event":"result","result":{"conversation_id":"","status":"ERROR","error":"invalid model selection"}}"#
        #expect(AntigravityAdapter.parse(line: failed) == .result(text: "invalid model selection", ok: false, usage: nil))
        let tool = #"{"event":"step_update","step_update":{"step_index":2,"state":"ACTIVE","step_type":"tool","tool_name":"run_command"}}"#
        #expect(AntigravityAdapter.parse(line: tool) == .activity("명령 실행 중"))
        let read = #"{"event":"step_update","step_update":{"step_index":3,"state":"ACTIVE","step_type":"tool","tool_name":"read_file","tool_info":{"name":"read_file","parameters":{"Path":"/Users/x/proj/strategy/breakout.py"}}}}"#
        #expect(AntigravityAdapter.parse(line: read) == .activity("파일 읽는 중: strategy/breakout.py"))
    }

    @Test func antigravity_권한이_설정으로_옮겨진다() throws {
        func make(_ permission: Permission, first: Bool = true) -> (args: [String], deny: [String], settings: [String: Any]) {
            let request = TurnRequest(kind: .antigravity, model: "gemini-4-carbon-low", permission: permission,
                                      cliSessionID: "d7726195", isFirstTurn: first, prompt: "질문", rules: "규칙")
            let args = AntigravityAdapter.arguments(for: request, protectedPaths: ["/w/.env"])
            let json = args[args.firstIndex(of: "--settings")! + 1]
            let settings = try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
            return (args, (settings["permissions"] as! [String: Any])["deny"] as! [String], settings)
        }
        // 글은 표준 입력으로 가므로 -p 를 쓰지 않는다. 규칙은 첫 차례 글 앞에 붙는다.
        let first = make(.read)
        #expect(!first.args.contains("-p") && !first.args.contains("--print"))
        #expect(!first.args.contains("--conversation") && first.args.contains("gemini-4-carbon-low"))
        let firstRequest = TurnRequest(kind: .antigravity, isFirstTurn: true, prompt: "질문", rules: "규칙")
        #expect(AntigravityAdapter.prompt(for: firstRequest).contains("규칙"))
        #expect(AntigravityAdapter.prompt(for: firstRequest).hasSuffix("질문"))
        // 이어지는 차례는 agy가 알려 준 대화 ID로 잇는다.
        let later = make(.read, first: false)
        #expect(later.args[later.args.firstIndex(of: "--conversation")! + 1] == "d7726195")

        // 어떤 단계도 자동 모드(설정 없음)로 돌리지 않는다.
        #expect(make(.talk).deny.contains("read_file(*)") && make(.talk).settings["toolPermission"] as? String == "strict")
        #expect(first.deny.contains("write_file(*)") && first.deny.contains("command(*)"))
        #expect(first.deny.contains("read_file(/w/.env)") && first.settings["agentMode"] as? String == "")
        let edit = make(.edit)
        #expect(edit.args.contains("accept-edits") && edit.deny.contains("command(*)"))
        #expect(edit.deny.contains("write_file(/w/.env)") && !edit.deny.contains("write_file(*)"))
        let run = make(.run)
        #expect(run.settings["enableTerminalSandbox"] as? Bool == true)
        #expect(run.settings["toolPermission"] as? String == "proceed-in-sandbox")
        #expect(run.deny.contains("read_file(*)") && run.deny.contains("write_file(*)"))
        #expect(!run.deny.contains("command(*)") && run.deny.contains("read_file(/w/.env)"))
        #expect(run.deny.contains { $0.hasSuffix("/.ssh)") })
    }

    @Test func 작업_폴더를_훑어_가릴_경로와_파일_목록을_만든다() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("parley-scan-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        for folder in ["src/deep", "node_modules/pkg", "conf"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        for file in [".env", "README.md", "src/main.py", "src/deep/.env.local", "src/deep/util.py",
                     "conf/server.pem", "conf/app.yaml", "node_modules/pkg/index.js"] {
            try "x".write(to: root.appendingPathComponent(file), atomically: true, encoding: .utf8)
        }
        let patterns = AppSettings.defaultProtectedPatterns
        let base = WorkspaceScan.realPath(root)
        let protected = Set(WorkspaceScan.protectedPaths(in: root, patterns: patterns))
        // 하위 폴더의 비밀 파일까지 절대 경로로 잡고, 덩치 큰 폴더는 폴더째로 가린다.
        #expect(protected == [base + "/.env", base + "/src/deep/.env.local", base + "/conf/server.pem", base + "/node_modules"])
        #expect(WorkspaceScan.fileListing(in: root, patterns: patterns)
                == ["README.md", "conf/app.yaml", "src/deep/util.py", "src/main.py"])
    }

    @Test func antigravity_모델_목록을_읽는다() {
        let output = "Fetching available models...\ngemini-4-neon-high\tGemini 4 Neon (High)\nclaude-opus-5-5-low\tClaude Opus 5.5 (Low)\n"
        let models = AgentDetector.parseAntigravityModels(output)
        #expect(models.map(\.id) == ["gemini-4-neon-high", "claude-opus-5-5-low"])
        #expect(models.first?.label == "Gemini 4 Neon (High)")
        #expect(AgentDetector.parseAntigravityModels("Not signed in").isEmpty)
    }

    @Test func claude_첫_차례와_이어가기가_구분된다() {
        let first = ClaudeAdapter.arguments(for: TurnRequest(kind: .claude, cliSessionID: "abc", isFirstTurn: true,
                                                             prompt: "x", rules: "규칙"))
        #expect(first.contains("--session-id") && first.contains("--append-system-prompt"))
        let later = ClaudeAdapter.arguments(for: TurnRequest(kind: .claude, cliSessionID: "abc", isFirstTurn: false,
                                                             prompt: "x", rules: "규칙"))
        #expect(later.contains("--resume") && !later.contains("--session-id"))
    }

    @Test func grok_스트림과_권한() {
        #expect(GrokAdapter.parse(line: #"{"type":"text","data":"안녕"}"#) == .text("안녕"))
        #expect(GrokAdapter.parse(line: #"{"type":"error","message":"Not signed in."}"#) == .error("Not signed in."))
        let read = GrokAdapter.arguments(for: TurnRequest(kind: .grok, permission: .read, prompt: "x"))
        #expect(read.contains("read-only") && read.joined(separator: " ").contains("web_search"))
        // 명령 도구는 실행 단계에서만 준다.
        for permission in Permission.allCases {
            let args = GrokAdapter.arguments(for: TurnRequest(kind: .grok, permission: permission, prompt: "x"))
            #expect(args.joined(separator: " ").contains("run_terminal_cmd") == (permission == .run))
        }
    }

    @Test func ollama_요청과_응답() {
        let request = TurnRequest(kind: .ollama, model: "gemma", prompt: "질문", rules: "규칙",
                                  history: [ChatTurn(role: "user", content: "전"), ChatTurn(role: "assistant", content: "답")])
        let messages = OllamaAdapter.body(for: request)["messages"] as! [[String: String]]
        #expect(messages.map { $0["role"]! } == ["system", "user", "assistant", "user"])
        let parsed = OllamaAdapter.parse(line: #"{"message":{"role":"assistant","content":"조각"},"done":false}"#)
        #expect(parsed?.text == "조각" && parsed?.done == false)
        #expect(OllamaAdapter.parse(line: #"{"error":"model not found"}"#)?.error == "model not found")
    }
}

@Suite struct AgentDetectorTests {
    /// 가짜 실행 파일을 담은 폴더를 만든다.
    func makeBin(_ scripts: [String: String]) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("parley-bin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (name, body) in scripts {
            let url = dir.appendingPathComponent(name)
            try ProcessRunner.holdingLaunches {
                try ("#!/bin/sh\n" + body + "\n").write(to: url, atomically: true, encoding: .utf8)
            }
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
        return dir
    }

    @Test func 설치와_로그인_상태를_구분한다() async throws {
        let bin = try makeBin([
            "claude": #"if [ "$1" = "--version" ]; then echo "9.9.9 (Claude Code)"; else echo '{"loggedIn": true}'; fi"#,
            "grok": #"if [ "$1" = "--version" ]; then echo "grok 1.2.3"; else echo "You are not authenticated."; echo; echo "Available models:"; echo "  * grok-9 (default)"; echo "  - grok-8"; fi"#,
        ])
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("parley-home-\(UUID().uuidString)")
        let detector = AgentDetector(searchPaths: [bin.path], ollamaURL: "http://127.0.0.1:9", homeDirectory: home,
                                     environment: ["PATH": "/usr/bin:/bin"])
        let found = await detector.detectAll()
        let byKind = Dictionary(uniqueKeysWithValues: found.map { ($0.kind, $0) })

        #expect(found.map(\.kind) == AgentCatalog.all.map(\.kind))
        #expect(byKind[.claude]?.status == .ready)
        #expect(byKind[.claude]?.version == "9.9.9 (Claude Code)")
        #expect(byKind[.claude]?.path == bin.appendingPathComponent("claude").path)
        #expect(byKind[.grok]?.status == .needsLogin)
        #expect(byKind[.grok]?.models == ["grok-9", "grok-8"])
        #expect(byKind[.grok]?.hint?.contains("grok login") == true)
        #expect(byKind[.gemini]?.status == .notInstalled)
        #expect(byKind[.codex]?.status == .notInstalled)
        #expect(byKind[.ollama]?.status == .notInstalled)
    }

    @Test func 로그아웃된_claude는_로그인_필요로_뜬다() async throws {
        let bin = try makeBin(["claude": #"if [ "$1" = "--version" ]; then echo "1.0"; else echo '{"loggedIn": false}'; fi"#])
        let detector = AgentDetector(searchPaths: [bin.path], ollamaURL: "http://127.0.0.1:9",
                                     environment: ["PATH": "/usr/bin:/bin"])
        #expect(await detector.detect(.claude).status == .needsLogin)
    }

    @Test func 경로를_직접_지정하면_그것만_본다() async throws {
        let bin = try makeBin(["claude": #"echo '{"loggedIn": true}'"#, "my-claude": #"echo '{"loggedIn": true}'"#])
        var detector = AgentDetector(searchPaths: [bin.path], ollamaURL: "http://127.0.0.1:9",
                                     environment: ["PATH": "/usr/bin:/bin"])
        detector.overrides = [.claude: bin.appendingPathComponent("my-claude").path]
        #expect(await detector.detect(.claude).path?.hasSuffix("my-claude") == true)

        detector.overrides = [.claude: "/nonexistent/claude"]
        #expect(await detector.detect(.claude).status == .notInstalled)
    }

    @Test func ollama는_서버가_꺼져_있으면_서버_꺼짐이다() async throws {
        let bin = try makeBin(["ollama": #"echo "ollama version is 0.0.1""#])
        let detector = AgentDetector(searchPaths: [bin.path], ollamaURL: "http://127.0.0.1:9",
                                     environment: ["PATH": "/usr/bin:/bin"])
        let found = await detector.detect(.ollama)
        #expect(found.status == .serverDown)
        #expect(found.version == "ollama version is 0.0.1")
    }

    @Test func ollama_모델_목록을_읽는다() {
        let data = #"{"models":[{"name":"gemma4:latest"},{"name":"qwen:7b"}]}"#.data(using: .utf8)!
        #expect(AgentDetector.parseOllamaTags(data) == ["gemma4:latest", "qwen:7b"])
    }
}

@Suite struct SettingsTests {
    @Test func 기본_권한에는_펜을_주지_않는다() {
        var settings = AppSettings()
        settings.defaultPermissions = ["claude": .run, "ollama": .read]
        #expect(settings.defaultPermission(for: .claude) == .read)
        #expect(settings.defaultPermission(for: .ollama) == .talk)
        #expect(settings.defaultPermission(for: .grok) == .read)
    }

    @Test func 설정을_저장하고_다시_읽는다() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("parley-settings-\(UUID().uuidString).json")
        var settings = AppSettings()
        settings.commandOverrides = ["grok": "/opt/grok"]
        settings.maxRounds = 7
        settings.save(to: url)
        #expect(AppSettings.load(from: url) == settings)
        #expect(AppSettings.load(from: url).commandOverride(for: .grok) == "/opt/grok")
        #expect(AppSettings.load(from: url).commandOverride(for: .claude) == nil)
    }
}

@Suite struct ProcessRunnerTests {
    @Test func 줄_단위로_출력을_받는다() async throws {
        var lines: [String] = []
        for try await line in ProcessRunner.lines(executable: URL(fileURLWithPath: "/bin/sh"),
                                                  arguments: ["-c", "cat; echo 끝"], stdin: "하나\n둘\n") {
            lines.append(line)
        }
        #expect(lines == ["하나", "둘", "끝"])
    }

    @Test func 실패하면_표준_오류를_담아_던진다() async {
        do {
            for try await _ in ProcessRunner.lines(executable: URL(fileURLWithPath: "/bin/sh"),
                                                   arguments: ["-c", "echo 로그인 필요 >&2; exit 3"]) {}
            Issue.record("오류가 나야 한다")
        } catch let failure as ProcessFailure {
            #expect(failure.exitCode == 3)
            #expect(failure.errorDescription == "로그인 필요")
        } catch {
            Issue.record("다른 오류: \(error)")
        }
    }

    @Test func 받기를_그만두면_프로세스를_끝낸다() async throws {
        // exec 뒤에도 명령줄에 남도록 고유한 초 값을 표식으로 쓴다.
        let marker = "sleep 3\(Int.random(in: 100_000...999_999))"
        let task = Task {
            for try await _ in ProcessRunner.lines(executable: URL(fileURLWithPath: "/bin/sh"),
                                                   arguments: ["-c", "echo 시작; exec \(marker)"]) {}
        }
        try await Task.sleep(nanoseconds: 400_000_000)
        #expect(await isAlive(marker))
        task.cancel()
        _ = await task.result
        // SIGTERM이 막힌 자식은 잠시 뒤 SIGKILL로 끝나므로 넉넉히 기다린다.
        try await Task.sleep(nanoseconds: 1_000_000_000)
        #expect(await isAlive(marker) == false)
    }

    private func isAlive(_ marker: String) async -> Bool {
        let out = await ProcessRunner.capture(executable: URL(fileURLWithPath: "/usr/bin/pgrep"),
                                              arguments: ["-f", marker])
        return out?.exitCode == 0
    }

    @Test func 테마를_고른_적_없으면_다크로_읽는다() throws {
        let legacy = Data(#"{"maxRounds": 6}"#.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: legacy)
        #expect(settings.appearance == .dark)
        #expect(AppSettings().appearance == .dark)
        #expect(settings.maxRounds == 6)

        var changed = settings
        changed.appearance = .system
        let restored = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(changed))
        #expect(restored.appearance == .system)
    }
}
