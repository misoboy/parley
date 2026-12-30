import Foundation

/// Gemini와 Codex용 어댑터. 이 맥에 설치돼 있지 않아 실제 실행으로 확인하지 못했다 (미검증).
/// 출력 형식에 기대지 않도록 일반 글 출력을 그대로 흘려보내고, 대화 기록은 매번 프롬프트에 넣는다.
/// 자동 승인 옵션을 주지 않으므로 파일을 바꾸지 못한다.
public struct PlainCLIAdapter: AgentAdapter {
    public init() {}

    /// 세션을 이어 가지 않으므로 규칙과 이전 대화를 한 프롬프트로 합친다.
    public static func composedPrompt(for request: TurnRequest) -> String {
        // 표지는 규칙과 같은 언어(토론의 언어)로 적는다.
        let lang = request.resolvedLanguage
        var parts: [String] = []
        if !request.rules.isEmpty { parts.append(L("[규칙]", in: lang) + "\n\(request.rules)") }
        if !request.history.isEmpty {
            let log = request.history.map { turn in
                (turn.role == "assistant" ? L("[내 이전 발언]", in: lang) : L("[받은 내용]", in: lang)) + "\n" + turn.content
            }.joined(separator: "\n\n")
            parts.append(L("[지금까지의 대화]", in: lang) + "\n\(log)")
        }
        parts.append(L("[이번 요청]", in: lang) + "\n\(request.prompt)")
        return parts.joined(separator: "\n\n")
    }

    public static func arguments(for request: TurnRequest) -> [String] {
        let prompt = composedPrompt(for: request)
        switch request.kind {
        case .codex:
            var args = ["exec", "--skip-git-repo-check", "--sandbox", "read-only"]
            if let model = request.model, !model.isEmpty { args += ["-m", model] }
            return args + [prompt]
        default: // gemini
            var args: [String] = []
            if let model = request.model, !model.isEmpty { args += ["-m", model] }
            return args + ["-p", prompt]
        }
    }

    public func run(_ request: TurnRequest) -> AsyncThrowingStream<AgentEvent, Error> {
        // 예전 토론에 들어 있던 참가자도 막는다.
        if let note = AgentCatalog.spec(for: request.kind).blockedNote {
            return AsyncThrowingStream { $0.finish(throwing: AdapterError(note)) }
        }
        return .fromProcess(request, arguments: Self.arguments(for: request), stdin: nil,
                     handle: { line, collected in
            let piece = line + "\n"
            collected += piece
            return [.textDelta(piece)]
        }, finish: { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
    }
}
