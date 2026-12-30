import Foundation
import Testing
@testable import ParleyCore

/// 대본대로 답하는 가짜 에이전트. 참가자(세션 ID)별로 답을 순서대로 꺼낸다.
final class FakeAdapter: AgentAdapter, AdapterProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var scripts: [String: [String]] = [:]
    private var received: [String: [TurnRequest]] = [:]
    private var failing: Set<String> = []
    /// 정해 두면 차례마다 이만큼 썼다고 알린다.
    var usagePerTurn: TokenUsage?

    func script(_ participant: Participant, _ replies: [String]) {
        lock.lock(); scripts[participant.cliSessionID] = replies; lock.unlock()
    }

    func fail(_ participant: Participant) {
        lock.lock(); failing.insert(participant.cliSessionID); lock.unlock()
    }

    func requests(for participant: Participant) -> [TurnRequest] {
        lock.lock(); defer { lock.unlock() }
        return received[participant.cliSessionID] ?? []
    }

    func adapter(for kind: AgentKind) -> AgentAdapter { self }

    private func nextReply(for sessionID: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        var queue = scripts[sessionID] ?? []
        let reply = queue.isEmpty ? nil : queue.removeFirst()
        scripts[sessionID] = queue
        return reply
    }

    private var holdFrom: Int?

    /// 전체에서 `number`번째 요청부터 `release()`할 때까지 답을 붙잡는다. 도중에 끊기면 대본을 쓰지 않는다.
    /// 시간에 기대지 않고 "발언 도중"을 만들 때 쓴다.
    func hold(from number: Int) { lock.lock(); holdFrom = number; lock.unlock() }
    func release() { lock.lock(); holdFrom = nil; lock.unlock() }

    private var requestCount: Int {
        lock.lock(); defer { lock.unlock() }
        return received.values.reduce(0) { $0 + $1.count }
    }

    private func isHeld(_ number: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return holdFrom.map { number >= $0 } ?? false
    }

    /// 요청이 `count`개 들어올 때까지 기다린다.
    func waitForRequests(_ count: Int, timeout: TimeInterval = 5) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while requestCount < count && Date() < deadline { try? await Task.sleep(nanoseconds: 2_000_000) }
        return requestCount == count
    }

    func run(_ request: TurnRequest) -> AsyncThrowingStream<AgentEvent, Error> {
        lock.lock()
        received[request.cliSessionID, default: []].append(request)
        let number = received.values.reduce(0) { $0 + $1.count }
        let shouldFail = failing.contains(request.cliSessionID)
        lock.unlock()

        return AsyncThrowingStream { continuation in
            let task = Task {
                while self.isHeld(number) && !Task.isCancelled { try? await Task.sleep(nanoseconds: 2_000_000) }
                if Task.isCancelled {
                    continuation.finish(throwing: CancellationError())
                    return
                }
                if shouldFail {
                    continuation.finish(throwing: AdapterError("가짜 실패"))
                    return
                }
                guard let reply = self.nextReply(for: request.cliSessionID) else {
                    continuation.finish(throwing: AdapterError("대본이 떨어졌습니다"))
                    return
                }
                continuation.yield(.textDelta(reply))
                if let usage = self.usagePerTurn { continuation.yield(.usage(usage)) }
                continuation.yield(.finished(reply))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

func verdict(_ status: String, proposal: String? = nil, issues: [String] = []) -> String {
    var object: [String: Any] = ["status": status, "open_issues": issues]
    if let proposal { object["proposal"] = proposal }
    let data = try! JSONSerialization.data(withJSONObject: object)
    return "\n```verdict\n\(String(decoding: data, as: UTF8.self))\n```"
}

@MainActor
func waitUntilSettled(_ engine: DebateEngine, timeout: TimeInterval = 5) async {
    let deadline = Date().addingTimeInterval(timeout)
    while engine.isRunning && Date() < deadline {
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
}

@MainActor
func makeEngine(_ participants: [Participant], maxRounds: Int = 4, adapter: FakeAdapter,
                store: SessionStore? = nil) -> DebateEngine {
    var session = Session(topic: "신규 앱의 첫 분기 목표", maxRounds: maxRounds)
    session.participants = participants
    let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("parley-test-\(UUID().uuidString)")
    return DebateEngine(session: session, adapters: adapter, store: store,
                        runtime: EngineRuntime(executables: [:], scratchRoot: scratch))
}

@MainActor
@Suite struct EngineTests {
    let a = Participant(kind: .claude, name: "가")
    let b = Participant(kind: .grok, name: "나")

    @Test func 전원이_동의하면_합의하고_문서를_저장한다() async throws {
        let fake = FakeAdapter()
        fake.script(a, ["가의 초안" + verdict("propose", proposal: "가안"),
                        "종합했다" + verdict("propose", proposal: "합의안"),
                        "# 목표 문서\n\n## 목표\n합의안"])
        fake.script(b, ["나의 초안" + verdict("propose", proposal: "나안"),
                        "좋다" + verdict("agree"),
                        "문서 맞다" + verdict("agree")])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("parley-store-\(UUID().uuidString)")
        let store = SessionStore(root: root)
        let engine = makeEngine([a, b], adapter: fake, store: store)

        engine.start()
        await waitUntilSettled(engine)

        #expect(engine.session.phase == .awaitingApproval)
        #expect(engine.session.currentProposal == "합의안")
        #expect(engine.session.hasConsensus)
        #expect(engine.session.goalDocument?.hasPrefix("# 목표 문서") == true)

        engine.approveDocument()
        #expect(engine.session.phase == .done)
        let folder = store.folderURL(engine.session.folderName!)
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("result.md").path))
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("transcript.md").path))
        #expect(store.list().first?.topic == "신규 앱의 첫 분기 목표")
        #expect(store.load(engine.session.folderName!)?.messages.count == engine.session.messages.count)
    }

    @Test func 일라운드는_서로의_답을_보지_않는다() async throws {
        let fake = FakeAdapter()
        fake.script(a, ["가의 초안" + verdict("propose", proposal: "가안")])
        fake.script(b, ["나의 초안" + verdict("propose", proposal: "나안")])
        let engine = makeEngine([a, b], maxRounds: 1, adapter: fake)

        engine.start()
        await waitUntilSettled(engine)

        #expect(fake.requests(for: a).first?.prompt.contains("나의 초안") == false)
        #expect(fake.requests(for: b).first?.prompt.contains("가의 초안") == false)
        #expect(engine.session.currentProposal == nil)
    }

    @Test func 라운드_무제한이면_한도_없이_합의할_때까지_간다() async throws {
        let fake = FakeAdapter()
        // 쟁점이 매번 달라 반복 감지에 걸리지 않고, 6라운드째에 합의한다.
        fake.script(a, ["초안" + verdict("propose", proposal: "가안"),
                        "종합" + verdict("propose", proposal: "안1"),
                        "수정" + verdict("propose", proposal: "안2"),
                        "수정" + verdict("propose", proposal: "안3"),
                        "수정" + verdict("propose", proposal: "안4"),
                        "수정" + verdict("propose", proposal: "안5"),
                        "# 문서"])
        fake.script(b, ["초안" + verdict("propose", proposal: "나안"),
                        "이견" + verdict("object", issues: ["쟁점 하나"]),
                        "이견" + verdict("object", issues: ["쟁점 둘"]),
                        "이견" + verdict("object", issues: ["쟁점 셋"]),
                        "이견" + verdict("object", issues: ["쟁점 넷"]),
                        "동의" + verdict("agree"),
                        "확인" + verdict("agree")])
        let engine = makeEngine([a, b], maxRounds: 0, adapter: fake)
        #expect(engine.session.isUnlimited)

        engine.start()
        await waitUntilSettled(engine)

        #expect(engine.session.attention == nil)
        #expect(engine.session.phase == .awaitingApproval)
        #expect(engine.session.round >= 6)
        #expect(engine.session.maxRounds == 0)
    }

    @Test func 에이전트가_알려_준_토큰을_참가자별로_더한다() async throws {
        let fake = FakeAdapter()
        fake.usagePerTurn = TokenUsage(input: 100, output: 10)
        fake.script(a, ["초안" + verdict("propose", proposal: "가안")])
        fake.script(b, ["초안" + verdict("propose", proposal: "나안")])
        let engine = makeEngine([a, b], maxRounds: 1, adapter: fake)

        engine.start()
        await waitUntilSettled(engine)

        #expect(engine.session.participants[0].usage == TokenUsage(input: 100, output: 10))
        #expect(engine.session.totalUsage?.total == 220)
        #expect(engine.session.totalUsage?.turns == 2)
    }

    @Test func 최대_라운드에_닿으면_사용자를_부르고_결정을_전달한다() async throws {
        let fake = FakeAdapter()
        fake.script(a, ["초안" + verdict("propose", proposal: "가안"),
                        "결정대로 고쳤다" + verdict("propose", proposal: "결정 반영안")])
        fake.script(b, ["초안" + verdict("propose", proposal: "나안"),
                        "동의" + verdict("agree"),
                        "# 문서"])
        let engine = makeEngine([a, b], maxRounds: 1, adapter: fake)
        engine.setScribe(b.id)

        engine.start()
        await waitUntilSettled(engine)
        #expect(engine.session.phase == .needsUser)
        #expect(engine.session.attention == .maxRounds)

        engine.rule("출시는 3월로 한다")
        await waitUntilSettled(engine)

        #expect(engine.session.rulings == ["출시는 3월로 한다"])
        let secondPrompt = fake.requests(for: a)[1].prompt
        #expect(secondPrompt.contains("출시는 3월로 한다"))
        // 기준안이 없을 때는 다른 참가자의 초안 내용이 함께 전달된다.
        #expect(secondPrompt.contains("나안"))
        #expect(engine.session.currentProposal == "결정 반영안")
        #expect(engine.session.hasConsensus)
    }

    @Test func 같은_쟁점이_반복되면_사용자를_부른다() async throws {
        let fake = FakeAdapter()
        fake.script(a, ["초안" + verdict("propose", proposal: "가안"),
                        "종합" + verdict("propose", proposal: "안1"),
                        "조금 고침" + verdict("propose", proposal: "안2")])
        fake.script(b, ["초안" + verdict("propose", proposal: "나안"),
                        "비용이 문제" + verdict("object", issues: ["비용 상한"]),
                        "여전히 비용" + verdict("object", issues: ["비용  상한."])])
        let engine = makeEngine([a, b], maxRounds: 9, adapter: fake)

        engine.start()
        await waitUntilSettled(engine)

        #expect(engine.session.phase == .needsUser)
        #expect(engine.session.attention == .repeatedIssues)
        #expect(engine.session.currentProposal == "안2")
        #expect(engine.session.openIssuesByParticipant.first?.name == "나")
    }

    @Test func 판정_블록이_빠지면_한_번_다시_받는다() async throws {
        let fake = FakeAdapter()
        fake.script(a, ["판정 없이 말만 했다", verdict("propose", proposal: "가안")])
        let engine = makeEngine([a], adapter: fake)

        engine.start()
        await waitUntilSettled(engine)

        #expect(fake.requests(for: a).count == 2)
        #expect(fake.requests(for: a)[1].prompt == Prompts.verdictRetry)
        #expect(engine.session.currentProposal == "가안")
        #expect(engine.session.messages.first { $0.kind == .statement }?.text == "판정 없이 말만 했다")
    }

    @Test func 혼자일_때는_사용자와_다듬는다() async throws {
        let fake = FakeAdapter()
        fake.script(a, ["첫 안" + verdict("propose", proposal: "안1", issues: ["기한은 언제인가요?"]),
                        "반영했다" + verdict("propose", proposal: "안2"),
                        "# 문서"])
        let engine = makeEngine([a], adapter: fake)

        engine.start()
        await waitUntilSettled(engine)
        #expect(engine.session.attention == .soloReview)
        #expect(engine.session.currentProposal == "안1")

        engine.moderate("기한은 3월 말")
        await waitUntilSettled(engine)
        #expect(engine.session.attention == .soloReview)
        #expect(engine.session.currentProposal == "안2")
        #expect(fake.requests(for: a)[1].prompt.contains("기한은 3월 말"))
        #expect(fake.requests(for: a)[1].isFirstTurn == false)

        engine.finishNow()
        await waitUntilSettled(engine)
        #expect(engine.session.phase == .awaitingApproval)
        #expect(engine.session.goalDocument == "# 문서")
    }

    @Test func 도중에_합류한_에이전트는_지금까지의_발언을_받는다() async throws {
        let fake = FakeAdapter()
        fake.script(a, ["첫 안" + verdict("propose", proposal: "안1"), "# 문서"])
        fake.script(b, ["동의한다" + verdict("agree"), "문서 맞다" + verdict("agree")])
        let engine = makeEngine([a], adapter: fake)

        engine.start()
        await waitUntilSettled(engine)
        engine.addParticipant(b)
        engine.continueDebate()
        await waitUntilSettled(engine)

        let joined = engine.session.participants[1]
        let prompt = fake.requests(for: joined).first?.prompt ?? ""
        #expect(prompt.contains("신규 앱의 첫 분기 목표"))
        #expect(prompt.contains("첫 안"))
        #expect(prompt.contains("안1"))
        // 이미 동의한 '가'는 새 발언이 없어 건너뛰고 문서 작성으로만 한 번 더 불린다.
        #expect(fake.requests(for: a).count == 2)
        #expect(engine.session.phase == .awaitingApproval)
    }

    @Test func 에이전트가_실패하면_사용자를_부른다() async throws {
        let fake = FakeAdapter()
        fake.script(a, ["초안" + verdict("propose", proposal: "가안")])
        fake.fail(b)
        let engine = makeEngine([a, b], adapter: fake)

        engine.start()
        await waitUntilSettled(engine)

        #expect(engine.session.phase == .needsUser)
        #expect(engine.session.attention == .agentFailed("나"))
        #expect(engine.live[engine.session.participants[1].id] == .failed)
    }

    @Test func 펜은_한_명만_쥔다() async throws {
        let ollama = Participant(kind: .ollama, name: "다")
        let engine = makeEngine([a, b, ollama], adapter: FakeAdapter())

        engine.setPermission(a.id, .edit)
        #expect(engine.session.participants[0].permission == .edit)

        engine.setPermission(b.id, .edit)
        #expect(engine.session.participants[0].permission == .read)
        #expect(engine.session.participants[1].permission == .edit)

        // 실행 권한도 같은 펜이다. 새로 주면 편집을 쥔 쪽이 읽기로 내려간다.
        engine.setPermission(a.id, .run)
        #expect(engine.session.participants[0].permission == .run)
        #expect(engine.session.participants[1].permission == .read)
        engine.setPermission(b.id, .edit)
        #expect(engine.session.participants[0].permission == .read)

        // 도구를 못 쓰는 에이전트는 말만 가능하고, 펜을 달라고 해도 다른 사람의 펜을 뺏지 않는다.
        engine.setPermission(ollama.id, .edit)
        #expect(engine.session.participants[2].permission == .talk)
        #expect(engine.session.participants[1].permission == .edit)
    }

    @Test func 정지하면_진행이_멈춘다() async throws {
        let fake = FakeAdapter()
        fake.script(a, ["초안" + verdict("propose", proposal: "가안")])
        fake.script(b, ["초안" + verdict("propose", proposal: "나안")])
        let engine = makeEngine([a, b], maxRounds: 1, adapter: fake)
        engine.start()
        engine.stop()
        await waitUntilSettled(engine)
        #expect(engine.session.phase == .stopped)
        #expect(engine.isRunning == false)
    }

    /// 합의까지 가는 대본. 1라운드 초안, 2라운드에 가가 종합안을 내고 나가 동의한다.
    private func scriptToConsensus(_ fake: FakeAdapter) {
        fake.script(a, ["초안" + verdict("propose", proposal: "가안"),
                        "종합" + verdict("propose", proposal: "종합안"),
                        "# 문서"])
        fake.script(b, ["초안" + verdict("propose", proposal: "나안"),
                        "동의" + verdict("agree"),
                        "확인" + verdict("agree")])
    }

    @Test func 일시정지했다가_이어서_진행하면_합의까지_간다() async throws {
        let fake = FakeAdapter()
        fake.hold(from: 1)
        scriptToConsensus(fake)
        let engine = makeEngine([a, b], maxRounds: 4, adapter: fake)

        engine.start()
        #expect(await fake.waitForRequests(2))
        engine.pause()
        fake.release()
        await waitUntilSettled(engine)
        // 하던 발언은 끝까지 받고 멈춘다.
        #expect(engine.session.phase == .paused)
        let spokenWhilePaused = engine.session.messages.count
        try await Task.sleep(nanoseconds: 120_000_000)
        #expect(engine.session.messages.count == spokenWhilePaused)

        engine.resume()
        await waitUntilSettled(engine)
        #expect(engine.session.phase == .awaitingApproval)
        #expect(engine.session.currentProposal == "종합안")
    }

    @Test func 정지했다가_이어서_진행하면_끊긴_차례부터_다시_한다() async throws {
        let fake = FakeAdapter()
        fake.hold(from: 1)
        scriptToConsensus(fake)
        let engine = makeEngine([a, b], maxRounds: 4, adapter: fake)

        // 1라운드 발언 도중에 끊는다.
        engine.start()
        #expect(await fake.waitForRequests(2))
        engine.stop()
        await waitUntilSettled(engine)
        #expect(engine.session.phase == .stopped)
        fake.release()

        engine.resume()
        await waitUntilSettled(engine)
        #expect(engine.session.phase == .awaitingApproval)
        #expect(engine.session.currentProposal == "종합안")

        // 2라운드 발언 도중에 끊어도 같다.
        let fake2 = FakeAdapter()
        fake2.hold(from: 3)
        scriptToConsensus(fake2)
        let engine2 = makeEngine([a, b], maxRounds: 4, adapter: fake2)
        engine2.start()
        #expect(await fake2.waitForRequests(3))
        engine2.stop()
        await waitUntilSettled(engine2)
        #expect(engine2.session.phase == .stopped)
        fake2.release()
        engine2.resume()
        await waitUntilSettled(engine2)
        #expect(engine2.session.phase == .awaitingApproval)
    }
}

@MainActor
@Suite struct WorkspaceTests {
    /// 비밀 파일과 일반 파일이 섞인 작업 폴더를 만든다.
    func makeWorkspace() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("parley-ws-\(UUID().uuidString)/coin-demo")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("src"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent(".git"), withIntermediateDirectories: true)
        for name in [".env", ".env.local", "server.pem", "CLAUDE.md", "README.md", "my_secrets.json"] {
            try "x".write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        return dir
    }

    @Test func 작업_폴더_개요에서_비밀_파일과_부속_폴더는_빠진다() throws {
        let folder = try makeWorkspace()
        let reader = Participant(kind: .claude, name: "가", permission: .read)
        let engine = makeEngine([reader], adapter: FakeAdapter())
        engine.setWorkFolder(folder.path)

        let brief = try #require(engine.workspaceBrief(for: reader))
        #expect(brief.name == "coin-demo")
        #expect(brief.entries == ["CLAUDE.md", "README.md", "src/"])
        #expect(brief.canRead && !brief.canEdit)
    }

    @Test func 읽을_수_있는_참가자와_없는_참가자가_다른_안내를_받는다() async throws {
        let folder = try makeWorkspace()
        let reader = Participant(kind: .claude, name: "가", permission: .read)
        let talker = Participant(kind: .ollama, name: "나", model: "gemma", permission: .talk)
        let fake = FakeAdapter()
        fake.script(reader, ["초안" + verdict("propose", proposal: "가안")])
        fake.script(talker, ["초안" + verdict("propose", proposal: "나안")])
        let engine = makeEngine([reader, talker], maxRounds: 1, adapter: fake)
        engine.setWorkFolder(folder.path)

        engine.start()
        await waitUntilSettled(engine)

        let readerRequest = try #require(fake.requests(for: reader).first)
        #expect(readerRequest.prompt.contains("[작업 폴더] coin-demo"))
        #expect(readerRequest.prompt.contains("CLAUDE.md, README.md, src/"))
        #expect(readerRequest.prompt.contains("직접 읽어 사실을 확인해라"))
        #expect(readerRequest.prompt.contains(".env") == false)
        #expect(readerRequest.rules.contains("근거가 된 파일 경로"))
        #expect(readerRequest.cwd.path == folder.path)
        #expect(readerRequest.protectedPatterns.contains(".env"))

        let talkerRequest = try #require(fake.requests(for: talker).first)
        #expect(talkerRequest.prompt.contains("파일을 읽을 수 없다"))
        // 파일 도구가 없는 에이전트는 작업 폴더에서 띄우지 않는다.
        #expect(talkerRequest.cwd.path != folder.path)
        #expect(engine.canReadWorkspace(engine.session.participants[0]))
        #expect(engine.canReadWorkspace(engine.session.participants[1]) == false)
    }

    @Test func 작업_폴더가_없으면_안내도_없다() async throws {
        let a = Participant(kind: .claude, name: "가")
        let fake = FakeAdapter()
        fake.script(a, ["초안" + verdict("propose", proposal: "가안")])
        let engine = makeEngine([a], adapter: fake)
        engine.start()
        await waitUntilSettled(engine)
        let request = try #require(fake.requests(for: a).first)
        #expect(request.prompt.contains("[작업 폴더]") == false)
        #expect(request.rules.contains("근거가 된 파일 경로") == false)
    }

    @Test func 비밀_파일_차단_규칙이_붙는다() {
        var request = TurnRequest(kind: .claude, permission: .read, prompt: "x")
        request.protectedPatterns = [".env", "*.pem"]
        let args = ClaudeAdapter.arguments(for: request)
        let index = args.firstIndex(of: "--disallowedTools")!
        #expect(Array(args[(index + 1)...]) == ["Read(.env)", "Read(**/.env)", "Read(*.pem)", "Read(**/*.pem)"])

        request.permission = .edit
        let editArgs = ClaudeAdapter.arguments(for: request)
        #expect(editArgs.contains("Edit(**/.env)") && editArgs.contains("Read(**/.env)"))

        request.permission = .talk
        #expect(!ClaudeAdapter.arguments(for: request).contains("--disallowedTools"))

        #expect(!GrokAdapter.arguments(for: TurnRequest(kind: .grok, permission: .read, prompt: "x")).contains("--deny"))
        var grokRequest = TurnRequest(kind: .grok, permission: .read, prompt: "x")
        grokRequest.protectedPatterns = [".env"]
        #expect(GrokAdapter.arguments(for: grokRequest).contains("Read(**/.env)"))
    }

    @Test func 예전_설정_파일도_읽고_최근_폴더는_여덟_개까지_둔다() throws {
        let old = #"{"commandOverrides":{},"defaultModels":{},"defaultPermissions":{},"maxRounds":6,"ollamaURL":"http://localhost:11434"}"#
        var settings = try JSONDecoder().decode(AppSettings.self, from: old.data(using: .utf8)!)
        #expect(settings.maxRounds == 6)
        #expect(settings.protectedPatterns == AppSettings.defaultProtectedPatterns)

        for index in 0..<10 { settings.noteWorkFolder("/tmp/f\(index)") }
        settings.noteWorkFolder("/tmp/f5")
        #expect(settings.recentWorkFolders.count == 8)
        #expect(settings.recentWorkFolders.first == "/tmp/f5")
        #expect(settings.recentWorkFolders.filter { $0 == "/tmp/f5" }.count == 1)
    }
}
