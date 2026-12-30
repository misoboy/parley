import Foundation

/// Grok CLI를 비대화형으로 돌린다.
/// grok 1.0.67에 들어 있는 문서(~/.grok/README.md)의 형식대로 썼다. 로그인이 안 돼 있어 실제 실행은 아직 확인하지 못했다.
public struct GrokAdapter: AgentAdapter {
    public init() {}

    public static func arguments(for request: TurnRequest) -> [String] {
        var args = ["-p", request.prompt, "--output-format", "streaming-json",
                    "-s", request.cliSessionID, "--cwd", request.cwd.path,
                    "--no-subagents", "--always-approve"]
        if let model = request.model, !model.isEmpty { args += ["-m", model] }
        if !request.rules.isEmpty { args += ["--rules", request.rules] }

        // 도구는 허용 목록으로만 준다. 셸 명령 도구는 실행 단계에서만 준다.
        // 쓰기는 샌드박스로도 한 번 더 막는다 (read-only는 작업 폴더에 쓸 수 없다).
        let web = request.webAccess ? ",web_search,web_fetch" : ""
        if !request.webAccess && request.permission != .talk { args += ["--disable-web-search"] }
        switch request.permission {
        case .talk:
            args += ["--tools", "todo_write", "--disable-web-search", "--sandbox", "read-only"]
        case .read:
            args += ["--tools", "read_file,grep,list_dir" + web, "--sandbox", "read-only"]
        case .edit:
            args += ["--tools", "read_file,grep,list_dir" + web + ",search_replace,write",
                     "--sandbox", "workspace"]
        case .run:
            // 명령은 작업 폴더 샌드박스 안에서만 돈다.
            args += ["--tools", "read_file,grep,list_dir" + web + ",search_replace,write,run_terminal_cmd",
                     "--sandbox", "workspace"]
        }
        if request.permission != .talk {
            for rule in request.denyRules(tools: request.permission.holdsPen ? ["Read", "Edit"] : ["Read"]) {
                args += ["--deny", rule]
            }
        }
        return args
    }

    public enum Parsed: Equatable {
        case text(String)
        case thought
        case end
        case error(String)
    }

    public static func parse(line: String) -> Parsed? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = object["type"] as? String else { return nil }
        switch type {
        case "text": return .text(object["data"] as? String ?? "")
        case "thought": return .thought
        case "end": return .end
        case "error": return .error(object["message"] as? String ?? L("Grok 오류"))
        default: return nil
        }
    }

    public func run(_ request: TurnRequest) -> AsyncThrowingStream<AgentEvent, Error> {
        .fromProcess(request, arguments: Self.arguments(for: request), stdin: nil,
                     handle: { line, collected in
            guard let parsed = Self.parse(line: line) else { return [] }
            switch parsed {
            case .text(let text):
                collected += text
                return [.textDelta(text)]
            case .thought:
                return [.activity(L("생각 중"))]
            case .end:
                return []
            case .error(let message):
                throw AdapterError(message)
            }
        }, finish: { $0 })
    }
}
