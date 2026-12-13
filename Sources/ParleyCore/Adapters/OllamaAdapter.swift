import Foundation

/// 로컬 Ollama 서버의 /api/chat 을 스트리밍으로 부른다. 도구는 없고 대화 기록은 앱이 넘긴다.
public struct OllamaAdapter: AgentAdapter {
    public init() {}

    public static func body(for request: TurnRequest) -> [String: Any] {
        var messages: [[String: String]] = []
        if !request.rules.isEmpty { messages.append(["role": "system", "content": request.rules]) }
        for turn in request.history { messages.append(["role": turn.role, "content": turn.content]) }
        messages.append(["role": "user", "content": request.prompt])
        return ["model": request.model ?? "", "messages": messages, "stream": true]
    }

    /// 한 줄에서 글 조각과 끝 여부, 오류를 읽는다.
    public static func parse(line: String) -> (text: String, done: Bool, error: String?)? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let error = object["error"] as? String { return ("", true, error) }
        let text = (object["message"] as? [String: Any])?["content"] as? String ?? ""
        return (text, object["done"] as? Bool ?? false, nil)
    }

    /// 마지막 줄(done)에 담긴 토큰 수.
    public static func parseUsage(line: String) -> TokenUsage? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["done"] as? Bool == true,
              let output = object["eval_count"] as? Int else { return nil }
        return TokenUsage(input: object["prompt_eval_count"] as? Int ?? 0, output: output)
    }

    public func run(_ request: TurnRequest) -> AsyncThrowingStream<AgentEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard let model = request.model, !model.isEmpty else {
                        throw AdapterError(L("Ollama 모델이 정해지지 않았습니다"))
                    }
                    _ = model
                    guard let url = URL(string: request.ollamaURL)?.appendingPathComponent("api/chat") else {
                        throw AdapterError(L("Ollama 주소가 잘못됐습니다"))
                    }
                    var urlRequest = URLRequest(url: url)
                    urlRequest.httpMethod = "POST"
                    urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    urlRequest.timeoutInterval = 600
                    urlRequest.httpBody = try JSONSerialization.data(withJSONObject: Self.body(for: request))

                    let (bytes, response) = try await URLSession.shared.bytes(for: urlRequest)
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    var collected = ""
                    for try await line in bytes.lines {
                        guard let parsed = Self.parse(line: line) else { continue }
                        if let error = parsed.error { throw AdapterError("Ollama: \(error)") }
                        if !parsed.text.isEmpty {
                            collected += parsed.text
                            continuation.yield(.textDelta(parsed.text))
                        }
                        if let usage = Self.parseUsage(line: line) { continuation.yield(.usage(usage)) }
                    }
                    if status != 200 && collected.isEmpty {
                        throw AdapterError(L("Ollama 서버가 %lld로 응답했습니다", status))
                    }
                    continuation.yield(.finished(collected))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
