import Foundation

/// Antigravity CLI(`agy`)를 비대화형으로 돌린다. 1.5.30에서 실측한 형식 기준.
///
/// - 대화 ID는 agy가 정해서 첫 줄(init)에 알려 준다. 받아 두었다가 다음 차례에 `--conversation`으로 잇는다.
/// - 시스템 지시를 넣는 옵션이 없어 토론 규칙은 첫 차례 글 앞에 붙인다. 글은 표준 입력으로 넘긴다.
/// - 옵션 없이 돌리면 자동 모드가 되어 폴더 밖에 쓰고, 샌드박스에서 막힌 명령을 밖에서 다시 돌리고,
///   명령으로 .env 를 읽는다. 그래서 단계마다 설정을 명시해서 막는다.
/// - 권한 규칙은 글롭을 못 쓰고 경로가 고정이라, 가릴 파일은 폴더를 훑어 절대 경로로 하나씩 넘긴다.
/// - 그 규칙은 대소문자만 바꾼 이름(.ENV)을 놓친다 (1.6.4 실측). 그래서 읽기와 편집은 `KernelSandbox`로 감싸고,
///   감쌀 수 없는 실행 단계에서는 파일 도구를 모두 막아 agy의 명령 샌드박스를 거치게 한다.
public struct AntigravityAdapter: AgentAdapter {
    public init() {}

    public static func prompt(for request: TurnRequest) -> String {
        var prompt = request.prompt
        if request.permission == .run {
            prompt = L("[파일 도구는 막혀 있다. 파일은 셸 명령으로 읽고 고친다]", in: request.resolvedLanguage) + "\n\n" + prompt
        }
        guard request.isFirstTurn, !request.rules.isEmpty else { return prompt }
        return L("[토론 규칙: 이 대화가 끝날 때까지 지킨다]", in: request.resolvedLanguage) + "\n\(request.rules)\n\n\(prompt)"
    }

    /// 단계별 설정. `protectedPaths`는 가릴 파일과 폴더의 절대 경로다.
    public static func settings(for request: TurnRequest, protectedPaths: [String], home: String = NSHomeDirectory()) -> [String: Any] {
        func rules(_ actions: [String], _ paths: [String]) -> [String] {
            paths.flatMap { path in actions.map { "\($0)(\(path))" } }
        }
        // 검색 도구는 규칙으로 끌 수 없어, 웹을 꺼도 페이지를 여는 것만 막힌다.
        let web = request.webAccess ? [] : ["read_url(*)", "execute_url(*)"]
        switch request.permission {
        case .talk:
            // 웹 검색 도구는 권한 규칙으로 끌 수 없어 남는다.
            return ["agentMode": "", "toolPermission": "strict",
                    "permissions": ["deny": ["read_file(*)", "write_file(*)", "command(*)", "read_url(*)",
                                             "execute_url(*)", "mcp(*)"]]]
        case .read:
            return ["agentMode": "",
                    "permissions": ["deny": ["write_file(*)", "command(*)"] + web + rules(["read_file"], protectedPaths)]]
        case .edit:
            return ["permissions": ["deny": ["command(*)"] + web + rules(["read_file", "write_file"], protectedPaths)]]
        case .run:
            // 명령은 폴더 밖도 읽을 수 있으므로, 키가 모이는 홈 폴더 몇 곳을 따로 가린다.
            let homeSecrets = [".ssh", ".aws", ".gnupg", ".kube", ".docker", ".config/gcloud", ".netrc",
                               ".npmrc", ".pypirc"].map { home + "/" + $0 }
            return ["toolPermission": "proceed-in-sandbox", "enableTerminalSandbox": true,
                    "permissions": ["deny": ["read_file(*)", "write_file(*)"] + web + rules(["read_file", "write_file"], protectedPaths)
                                    + rules(["read_file"], homeSecrets)]]
        }
    }

    public static func arguments(for request: TurnRequest, protectedPaths: [String] = []) -> [String] {
        var args = ["--output-format", "stream-json", "--disable-slash-commands"]
        if let model = request.model, !model.isEmpty { args += ["--model", model] }
        if !request.isFirstTurn { args += ["--conversation", request.cliSessionID] }
        if request.permission.holdsPen { args += ["--mode", "accept-edits"] }
        let settings = settings(for: request, protectedPaths: protectedPaths)
        if let data = try? JSONSerialization.data(withJSONObject: settings, options: [.sortedKeys]) {
            args += ["--settings", String(decoding: data, as: UTF8.self)]
        }
        return args
    }

    static func usesKernelSandbox(_ request: TurnRequest) -> Bool {
        #if os(macOS)
        return request.permission == .read || request.permission == .edit
        #else
        return false
        #endif
    }

    /// 읽기와 편집 단계는 agy를 커널 샌드박스 안에서 띄운다.
    static func launch(_ request: TurnRequest, arguments: [String]) -> (request: TurnRequest, arguments: [String]) {
        guard usesKernelSandbox(request), let executable = request.executable else { return (request, arguments) }
        var wrapped = request
        wrapped.executable = KernelSandbox.launcher
        let profile = KernelSandbox.profile(root: WorkspaceScan.realPath(request.cwd), patterns: request.protectedPatterns)
        // 공용 서버에 붙으면 파일을 읽는 쪽이 샌드박스 밖에 있게 된다.
        return (wrapped, ["-p", profile, executable, "--no-server"] + arguments)
    }

    public enum Parsed: Equatable {
        case conversation(String)
        case delta(String)
        case activity(String)
        case result(text: String, ok: Bool, usage: TokenUsage?)
    }

    /// 스트림 한 줄을 해석한다. 모르는 줄은 무시한다.
    public static func parse(line: String) -> Parsed? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let event = object["event"] as? String else { return nil }
        switch event {
        case "init":
            return (object["conversation_id"] as? String).flatMap { $0.isEmpty ? nil : .conversation($0) }
        case "step_update":
            guard let step = object["step_update"] as? [String: Any],
                  let type = step["step_type"] as? String else { return nil }
            if type == "agent_response" {
                guard let text = step["text_delta"] as? String, !text.isEmpty else { return nil }
                return .delta(text)
            }
            guard step["state"] as? String == "ACTIVE" else { return nil }
            if type == "tool" {
                var label = stepLabel(step["tool_name"] as? String ?? "")
                // 무엇을 하는 중인지 보이게 파일 이름이나 명령을 덧붙인다.
                if let parameters = (step["tool_info"] as? [String: Any])?["parameters"] as? [String: Any] {
                    if let path = parameters["Path"] as? String, !path.isEmpty {
                        label += ": " + path.split(separator: "/").suffix(2).joined(separator: "/")
                    } else if let command = parameters["CommandLine"] as? String, !command.isEmpty {
                        label += ": " + String(command.prefix(48))
                    } else if let query = parameters["query"] as? String, !query.isEmpty {
                        label += ": " + String(query.prefix(48))
                    }
                }
                return .activity(label)
            }
            if type == "subagent" { return .activity(L("하위 작업 중")) }
            return nil
        case "result":
            guard let result = object["result"] as? [String: Any] else { return nil }
            let status = result["status"] as? String ?? ""
            var usage: TokenUsage?
            if let used = result["usage"] as? [String: Any] {
                // agy의 input_tokens 에는 캐시에서 읽은 양이 빠져 있다. 다른 에이전트와 맞추려고 더한다.
                let cached = used["cache_read_tokens"] as? Int ?? 0
                usage = TokenUsage(input: (used["input_tokens"] as? Int ?? 0) + cached,
                                   output: (used["output_tokens"] as? Int ?? 0) + (used["thinking_tokens"] as? Int ?? 0),
                                   cached: cached)
            }
            var text = result["response"] as? String ?? ""
            var ok = status == "SUCCESS"
            if !ok {
                text = result["error"] as? String ?? text
            } else if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      let denied = result["denied_actions"] as? [[String: Any]], !denied.isEmpty {
                // 물어볼 사람이 없는 실행에서는 허락이 필요한 도구가 자동으로 거부되고 차례가 빈 채로 끝난다.
                let names = denied.compactMap { $0["display_name"] as? String ?? $0["action"] as? String }
                text = L("허락되지 않은 작업(%@)을 하려다 거부되어 답 없이 끝났습니다. 권한 단계를 올리거나, 작업 폴더 안에서만 일하도록 다시 시켜 주세요.",
                         names.joined(separator: ", "))
                ok = false
            }
            return .result(text: text, ok: ok, usage: usage)
        default:
            return nil
        }
    }

    static func stepLabel(_ tool: String) -> String {
        let name = tool.lowercased()
        if name.contains("search_web") || name.contains("url") || name.contains("browser") { return L("웹 찾는 중") }
        if name.contains("write") || name.contains("replace") || name.contains("edit") || name.contains("sed") { return L("파일 수정 중") }
        if name.contains("command") { return L("명령 실행 중") }
        if name.contains("grep") || name.contains("find") || name.contains("list") { return L("파일 찾는 중") }
        if name.contains("read") || name.contains("view") { return L("파일 읽는 중") }
        return L("작업 중")
    }

    public func run(_ request: TurnRequest) -> AsyncThrowingStream<AgentEvent, Error> {
        let state = ResultBox()
        let prompt = Self.prompt(for: request)
        // 글이 비면 agy가 대화형 화면을 띄우려 든다.
        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return AsyncThrowingStream { $0.finish(throwing: AdapterError(L("보낼 글이 비어 있습니다"))) }
        }
        var protected: [String] = []
        if request.permission != .talk {
            let scan = WorkspaceScan.scanProtected(in: request.cwd, patterns: request.protectedPatterns)
            // 커널 샌드박스는 목록이 없어도 이름으로 막지만, 그 밖에는 목록에서 빠진 파일이 그대로 읽힌다.
            guard scan.complete || Self.usesKernelSandbox(request) else {
                return AsyncThrowingStream { $0.finish(throwing: AdapterError(L("작업 폴더가 너무 커서 가릴 파일을 모두 확인하지 못했습니다. 더 작은 폴더를 고르거나 권한을 대화만으로 낮춰 주세요."))) }
            }
            protected = scan.paths
            // 에이전트가 링크를 풀지 않은 경로로 부를 수도 있어 두 가지 모두 넣는다.
            let real = WorkspaceScan.realPath(request.cwd)
            if real != request.cwd.path {
                protected += protected.map { request.cwd.path + $0.dropFirst(real.count) }
            }
        }
        let launch = Self.launch(request, arguments: Self.arguments(for: request, protectedPaths: protected))
        return .fromProcess(launch.request, arguments: launch.arguments, stdin: prompt,
                            handle: { line, collected in
            guard let parsed = Self.parse(line: line) else { return [] }
            switch parsed {
            case .conversation(let id):
                return [.session(id)]
            case .delta(let text):
                collected += text
                return [.textDelta(text)]
            case .activity(let note):
                return [.activity(note)]
            case .result(let text, let ok, let usage):
                if !ok { throw AdapterError(text.isEmpty ? L("Antigravity가 오류로 끝났습니다") : text) }
                state.set(text)
                return usage.map { [.usage($0)] } ?? []
            }
        }, finish: { collected in
            let final = state.value
            return final.isEmpty ? collected : final
        })
    }
}
