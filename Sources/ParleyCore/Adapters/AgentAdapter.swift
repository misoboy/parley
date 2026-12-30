import Foundation

public enum AgentEvent: Sendable, Equatable {
    case textDelta(String)   // 실시간으로 흘러오는 글 조각
    case activity(String)    // 도구 사용 같은 진행 표시
    case finished(String)    // 이번 차례의 최종 글
    case usage(TokenUsage)   // 이번 차례에 쓴 토큰
    case session(String)     // 에이전트가 정해 준 대화 ID. 다음 차례에 이어 쓴다.
}

/// 토큰 사용량. 에이전트가 알려 준 값을 그대로 더한다.
public struct TokenUsage: Codable, Sendable, Equatable {
    /// 입력 토큰. 캐시에서 읽은 것과 캐시에 쓴 것을 포함한다.
    public var input: Int
    public var output: Int
    /// 입력 가운데 캐시에서 읽은 양.
    public var cached: Int
    /// 에이전트가 알려 준 비용 추정(달러). 알려 주지 않으면 nil.
    public var costUSD: Double?
    /// 몇 번의 차례를 합친 값인지.
    public var turns: Int

    public init(input: Int = 0, output: Int = 0, cached: Int = 0, costUSD: Double? = nil, turns: Int = 1) {
        self.input = input
        self.output = output
        self.cached = cached
        self.costUSD = costUSD
        self.turns = turns
    }

    public static let zero = TokenUsage(turns: 0)
    public var total: Int { input + output }

    public static func + (lhs: TokenUsage, rhs: TokenUsage) -> TokenUsage {
        var cost: Double?
        if lhs.costUSD != nil || rhs.costUSD != nil { cost = (lhs.costUSD ?? 0) + (rhs.costUSD ?? 0) }
        return TokenUsage(input: lhs.input + rhs.input, output: lhs.output + rhs.output,
                          cached: lhs.cached + rhs.cached, costUSD: cost, turns: lhs.turns + rhs.turns)
    }
}

public struct ChatTurn: Codable, Sendable, Equatable {
    public var role: String   // "user" 또는 "assistant"
    public var content: String
    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
}

/// 한 차례 발언을 요청하는 데 필요한 것 전부.
public struct TurnRequest: Sendable {
    public var kind: AgentKind
    public var model: String?
    public var permission: Permission
    public var cliSessionID: String
    public var isFirstTurn: Bool
    public var prompt: String
    /// 토론 규칙. 시스템 지시로 들어간다.
    public var rules: String
    /// 세션을 스스로 기억하지 못하는 에이전트를 위한 이전 대화.
    public var history: [ChatTurn]
    public var cwd: URL
    public var executable: String?
    public var environment: [String: String]
    public var ollamaURL: String
    /// 읽기와 수정을 막을 파일 이름 패턴.
    public var protectedPatterns: [String] = []
    /// 읽기 단계부터 웹을 쓸 수 있는지. 끄면 작업 폴더의 내용이 웹 주소로 새어 나갈 길을 줄인다.
    public var webAccess = true
    /// 토론의 언어. 어댑터가 프롬프트에 덧붙이는 표지("[규칙]" 등)를 이 언어로 적는다. 없으면 앱의 언어를 따른다.
    public var language: Language?
    public var resolvedLanguage: Language { language ?? Localizer.language }

    /// 패턴을 `Read(...)` 같은 권한 규칙으로 바꾼다. 폴더 맨 위와 하위 폴더 모두에 걸리게 두 벌씩 만든다.
    public func denyRules(tools: [String]) -> [String] {
        var rules: [String] = []
        for pattern in protectedPatterns {
            // 괄호는 규칙의 끝으로 읽히므로 아무 글자 하나(?)로 바꿔 넣는다.
            let trimmed = pattern.trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: "(", with: "?").replacingOccurrences(of: ")", with: "?")
            guard !trimmed.isEmpty else { continue }
            for tool in tools {
                rules.append("\(tool)(\(trimmed))")
                rules.append("\(tool)(**/\(trimmed))")
            }
        }
        return rules
    }

    public init(kind: AgentKind, model: String? = nil, permission: Permission = .talk,
                cliSessionID: String = UUID().uuidString.lowercased(), isFirstTurn: Bool = true,
                prompt: String, rules: String = "", history: [ChatTurn] = [],
                cwd: URL = URL(fileURLWithPath: NSTemporaryDirectory()), executable: String? = nil,
                environment: [String: String] = ProcessRunner.childEnvironment(),
                ollamaURL: String = "http://localhost:11434") {
        self.kind = kind
        self.model = model
        self.permission = permission
        self.cliSessionID = cliSessionID
        self.isFirstTurn = isFirstTurn
        self.prompt = prompt
        self.rules = rules
        self.history = history
        self.cwd = cwd
        self.executable = executable
        self.environment = environment
        self.ollamaURL = ollamaURL
    }
}

public struct AdapterError: Error, LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public protocol AgentAdapter: Sendable {
    func run(_ request: TurnRequest) -> AsyncThrowingStream<AgentEvent, Error>
}

public protocol AdapterProviding: Sendable {
    func adapter(for kind: AgentKind) -> AgentAdapter
}

public struct DefaultAdapters: AdapterProviding {
    public init() {}
    public func adapter(for kind: AgentKind) -> AgentAdapter {
        switch kind {
        case .claude: return ClaudeAdapter()
        case .grok: return GrokAdapter()
        case .ollama: return OllamaAdapter()
        case .antigravity: return AntigravityAdapter()
        case .gemini, .codex: return PlainCLIAdapter()
        }
    }
}

extension AsyncThrowingStream where Element == AgentEvent, Failure == Error {
    /// 줄 단위 프로세스 출력을 에이전트 이벤트로 바꾸는 공통 틀.
    static func fromProcess(_ request: TurnRequest, arguments: [String], stdin: String?,
                            handle: @escaping @Sendable (String, inout String) throws -> [AgentEvent],
                            finish: @escaping @Sendable (String) throws -> String) -> Self {
        AsyncThrowingStream { continuation in
            guard let executable = request.executable else {
                continuation.finish(throwing: AdapterError(L("실행 파일을 찾지 못했습니다")))
                return
            }
            let task = Task {
                var collected = ""
                do {
                    let lines = ProcessRunner.lines(executable: URL(fileURLWithPath: executable),
                                                    arguments: arguments, cwd: request.cwd,
                                                    environment: request.environment, stdin: stdin)
                    for try await line in lines {
                        for event in try handle(line, &collected) { continuation.yield(event) }
                    }
                    continuation.yield(.finished(try finish(collected)))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
