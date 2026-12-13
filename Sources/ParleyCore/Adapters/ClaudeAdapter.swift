import Foundation

/// Claude Code CLI를 비대화형으로 돌린다. 2.1.346에서 실측한 형식 기준.
public struct ClaudeAdapter: AgentAdapter {
    public init() {}

    /// 권한 단계를 CLI 옵션으로 옮긴다.
    /// `--restricted`가 파일 도구를 작업 폴더 안으로 가두고, `--tools`에 적지 않은 도구를 없앤다.
    /// 실행 단계는 `sandboxSettingsPath`에 써 둔 샌드박스 설정과 함께 쓴다.
    public static func arguments(for request: TurnRequest, sandboxSettingsPath: String? = nil) -> [String] {
        var args = ["-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
                    "--restricted", "--strict-mcp-config", "--disable-slash-commands",
                    "--permission-prompts", "none"]
        if let model = request.model, !model.isEmpty { args += ["--model", model] }

        if request.isFirstTurn {
            args += ["--session-id", request.cliSessionID]
            if !request.rules.isEmpty { args += ["--append-system-prompt", request.rules] }
        } else {
            args += ["--resume", request.cliSessionID]
        }

        switch request.permission {
        case .talk:
            args += ["--tools", ""]
        case .read:
            args += ["--tools", "Read,Glob,Grep,WebSearch,WebFetch",
                     "--allowedTools", "WebSearch,WebFetch"]
        case .edit:
            args += ["--tools", "Read,Glob,Grep,WebSearch,WebFetch,Edit,Write",
                     "--allowedTools", "WebSearch,WebFetch",
                     "--permission-mode", "acceptEdits"]
        case .run:
            // Bash는 허용 목록에 넣지 않는다. 샌드박스 안에서 도는 명령만 설정이 자동으로 허용한다.
            // 샌드박스 설정이 없으면 Bash를 주지 않아 편집 단계와 같아진다.
            let tools = "Read,Glob,Grep,WebSearch,WebFetch,Edit,Write" + (sandboxSettingsPath == nil ? "" : ",Bash")
            if let sandboxSettingsPath { args += ["--settings", sandboxSettingsPath] }
            args += ["--tools", tools,
                     "--allowedTools", "WebSearch,WebFetch",
                     "--permission-mode", "acceptEdits"]
        }

        // 키나 비밀번호가 든 파일은 읽기, 검색, 수정 모두 막는다. (Read 규칙은 Grep에도 적용됨을 실측)
        let deny = request.denyRules(tools: request.permission.holdsPen ? ["Read", "Edit"] : ["Read"])
        if request.permission != .talk && !deny.isEmpty {
            args += ["--disallowedTools"] + deny
        }
        return args
    }

    /// 실행 단계에서 명령을 가둘 샌드박스 설정. 2.1.346에서 실측한 동작:
    /// 작업 폴더 밖 쓰기 차단, 가린 파일 읽기 차단(cat, python 모두), 허용 목록에 없는 네트워크 차단.
    public static func sandboxSettings(for request: TurnRequest) -> Data {
        // 샌드박스는 실제 경로로 비교한다 (/tmp 는 /private/tmp).
        let root = WorkspaceScan.realPath(request.cwd)
        var denyRead: [String] = []
        for pattern in request.protectedPatterns {
            let trimmed = pattern.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            denyRead.append("\(root)/**/\(trimmed)")
        }
        denyRead += ["~/.ssh", "~/.aws", "~/.gnupg", "~/.kube", "~/.docker", "~/.config/gcloud", "~/.netrc"]
        let settings: [String: Any] = [
            "sandbox": [
                "enabled": true,
                "failIfUnavailable": true,
                "autoAllowBashIfSandboxed": true,
                "allowUnsandboxedCommands": false,
                "filesystem": ["denyRead": denyRead],
                "network": ["allowedDomains": [String](), "strictAllowlist": true],
            ],
        ]
        return (try? JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }

    public enum Parsed: Equatable {
        case delta(String)
        case messageStart
        case tool(String)
        case result(text: String, isError: Bool)
    }

    /// 스트림 한 줄을 해석한다. 모르는 줄은 무시한다.
    public static func parse(line: String) -> Parsed? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = object["type"] as? String else { return nil }

        if type == "stream_event", let event = object["event"] as? [String: Any],
           let eventType = event["type"] as? String {
            // 하위 에이전트의 글은 본문에 섞지 않는다.
            if object["parent_tool_use_id"] is String { return nil }
            switch eventType {
            case "message_start":
                return .messageStart
            case "content_block_delta":
                if let delta = event["delta"] as? [String: Any], delta["type"] as? String == "text_delta",
                   let text = delta["text"] as? String {
                    return .delta(text)
                }
            case "content_block_start":
                if let block = event["content_block"] as? [String: Any],
                   block["type"] as? String == "tool_use", let name = block["name"] as? String {
                    return .tool(name)
                }
            default:
                break
            }
            return nil
        }

        if type == "result" {
            let isError = object["is_error"] as? Bool ?? false
            let text = object["result"] as? String ?? ""
            return .result(text: text, isError: isError)
        }
        return nil
    }

    /// result 줄에 담긴 이번 실행의 토큰 사용량.
    public static func parseUsage(line: String) -> TokenUsage? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["type"] as? String == "result",
              let usage = object["usage"] as? [String: Any] else { return nil }
        let fresh = usage["input_tokens"] as? Int ?? 0
        let cacheWrite = usage["cache_creation_input_tokens"] as? Int ?? 0
        let cacheRead = usage["cache_read_input_tokens"] as? Int ?? 0
        return TokenUsage(input: fresh + cacheWrite + cacheRead, output: usage["output_tokens"] as? Int ?? 0,
                          cached: cacheRead, costUSD: object["total_cost_usd"] as? Double)
    }

    static func toolLabel(_ name: String) -> String {
        switch name {
        case "Read": return L("파일 읽는 중")
        case "Glob", "Grep": return L("파일 찾는 중")
        case "WebSearch": return L("웹 검색 중")
        case "WebFetch": return L("웹 페이지 읽는 중")
        case "Edit", "Write": return L("파일 수정 중")
        case "Bash": return L("명령 실행 중")
        default: return L("%@ 사용 중", name)
        }
    }

    public func run(_ request: TurnRequest) -> AsyncThrowingStream<AgentEvent, Error> {
        let state = ResultBox()
        var settingsPath: String?
        if request.permission == .run {
            // 설정 파일은 작업 폴더 밖에 둔다. 에이전트가 고칠 수 없어야 한다.
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("parley-sandbox-\(request.cliSessionID).json")
            if (try? Self.sandboxSettings(for: request).write(to: url, options: .atomic)) != nil {
                settingsPath = url.path
            }
        }
        let cwd = request.cwd
        let usedSandbox = settingsPath != nil
        return .fromProcess(request, arguments: Self.arguments(for: request, sandboxSettingsPath: settingsPath),
                            stdin: request.prompt,
                            handle: { line, collected in
            guard let parsed = Self.parse(line: line) else { return [] }
            switch parsed {
            case .delta(let text):
                collected += text
                return [.textDelta(text)]
            case .messageStart:
                // 도구를 쓰고 다시 말할 때 앞 글과 붙지 않게 띄운다.
                if !collected.isEmpty && !collected.hasSuffix("\n\n") {
                    collected += "\n\n"
                    return [.textDelta("\n\n")]
                }
                return []
            case .tool(let name):
                return [.activity(Self.toolLabel(name))]
            case .result(let text, let isError):
                if isError { throw AdapterError(text.isEmpty ? L("Claude가 오류로 끝났습니다") : text) }
                state.set(text)
                return Self.parseUsage(line: line).map { [.usage($0)] } ?? []
            }
        }, finish: { collected in
            if usedSandbox { Self.removeSandboxLeftovers(in: cwd) }
            // 최종 답은 result에 담긴다. 없으면 흘러온 글을 쓴다.
            let final = state.value
            return final.isEmpty ? collected : final
        })
    }
}

extension ClaudeAdapter {
    /// 샌드박스로 돌리면 작업 폴더에 `.claude/.cc-writes`가 남는다. 비어 있을 때만 치운다.
    static func removeSandboxLeftovers(in cwd: URL) {
        let manager = FileManager.default
        let folder = cwd.appendingPathComponent(".claude", isDirectory: true)
        let leftover = folder.appendingPathComponent(".cc-writes", isDirectory: true)
        if let items = try? manager.contentsOfDirectory(atPath: leftover.path), items.isEmpty {
            try? manager.removeItem(at: leftover)
        }
        if let items = try? manager.contentsOfDirectory(atPath: folder.path), items.isEmpty {
            try? manager.removeItem(at: folder)
        }
    }
}

final class ResultBox: @unchecked Sendable {
    private let lock = NSLock()
    private var text = ""
    var value: String { lock.lock(); defer { lock.unlock() }; return text }
    func set(_ new: String) { lock.lock(); text = new; lock.unlock() }
}
