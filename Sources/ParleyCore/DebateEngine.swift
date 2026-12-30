import Foundation
import Observation

public enum LiveStatus: Equatable, Sendable {
    case idle, waiting, speaking, failed
}

/// 에이전트를 실제로 띄우는 데 필요한 환경. 자동 감지 결과로 채운다.
public struct EngineRuntime: Sendable {
    public var executables: [AgentKind: String]
    public var environment: [String: String]
    public var ollamaURL: String
    public var scratchRoot: URL
    public var protectedPatterns: [String]

    public init(executables: [AgentKind: String] = [:],
                environment: [String: String] = ProcessRunner.childEnvironment(),
                ollamaURL: String = "http://localhost:11434",
                scratchRoot: URL = AppSettings.supportDirectory.appendingPathComponent("scratch", isDirectory: true),
                protectedPatterns: [String] = AppSettings.defaultProtectedPatterns) {
        self.executables = executables
        self.environment = environment
        self.ollamaURL = ollamaURL
        self.scratchRoot = scratchRoot
        self.protectedPatterns = protectedPatterns
    }
}

/// 토론 한 판을 진행한다. 화면은 `session`과 `live`를 지켜보고, 사용자의 개입은 공개 메서드로 들어온다.
@MainActor
@Observable
public final class DebateEngine {
    public private(set) var session: Session
    public private(set) var live: [UUID: LiveStatus] = [:]
    public private(set) var isRunning = false
    /// 일시정지를 눌렀지만 지금 발언이 끝나기를 기다리는 중.
    public private(set) var pauseRequested = false

    @ObservationIgnored public var runtime: EngineRuntime
    @ObservationIgnored private let adapters: AdapterProviding
    @ObservationIgnored private let store: SessionStore?
    @ObservationIgnored private var runTask: Task<Void, Never>?
    @ObservationIgnored private var loopGeneration = 0
    @ObservationIgnored private var turnTasks: [UUID: Task<String, Error>] = [:]
    @ObservationIgnored private var raisedThisRound: [UUID: Set<String>] = [:]
    @ObservationIgnored private var raisedLastRound: [UUID: Set<String>] = [:]
    @ObservationIgnored private var spokeThisRound = 0
    @ObservationIgnored private var repeatCheckEnabled = true
    @ObservationIgnored private var revisionRequests: [String] = []
    @ObservationIgnored private var attentionDuringFinalize = false

    public init(session: Session = Session(), adapters: AdapterProviding = DefaultAdapters(),
                store: SessionStore? = SessionStore(), runtime: EngineRuntime = EngineRuntime()) {
        self.session = session
        self.adapters = adapters
        self.store = store
        self.runtime = runtime
    }

    // MARK: - 시작 전 설정

    public var canEditSetup: Bool { session.phase == .idle }

    public func setTopic(_ topic: String) { if canEditSetup { session.topic = topic } }
    public func setBackground(_ text: String) { if canEditSetup { session.background = text } }
    public func setWorkFolder(_ path: String?) { if canEditSetup { session.workFolder = path } }
    /// 0은 무제한.
    public func setMaxRounds(_ value: Int) { session.maxRounds = max(0, value) }
    public func setScribe(_ id: UUID?) { session.scribeID = id }

    // MARK: - 참가자

    public func addParticipant(_ participant: Participant) {
        var new = participant
        new.colorIndex = (session.participants.map(\.colorIndex).max() ?? -1) + 1
        new.permission = min(new.permission, AgentCatalog.spec(for: new.kind).maxPermission)
        if new.permission.holdsPen { demoteOtherPenHolders(except: new.id) }
        new.lastSeenIndex = 0
        session.participants.append(new)
        live[new.id] = .idle
        if session.phase != .idle { systemNote(L("새 참가자가 합류했습니다: %@", in: session.resolvedLanguage, new.name)) }
        persist()
    }

    public func removeParticipant(_ id: UUID) {
        guard let index = index(of: id) else { return }
        turnTasks[id]?.cancel()
        let name = session.participants[index].name
        session.participants.remove(at: index)
        if index < session.turnIndex { session.turnIndex -= 1 }
        if session.scribeID == id { session.scribeID = nil }
        live[id] = nil
        if session.phase != .idle { systemNote(L("참가자가 토론에서 빠졌습니다: %@", in: session.resolvedLanguage, name)) }
        persist()
    }

    public func updateParticipant(_ id: UUID, name: String? = nil, model: String?? = nil, role: String? = nil) {
        mutateParticipant(id) { p in
            if let name { p.name = name }
            if let role { p.role = role }
            // 모델을 바꾸면 에이전트 쪽 세션도 새로 시작한다. 시작 전에만 허용.
            if let model, !p.hasStarted { p.model = model }
        }
    }

    /// 권한을 바꾼다. 폴더를 바꿀 수 있는 권한(편집, 실행)은 한 세션에 하나뿐이라, 새로 주면 기존 보유자는 읽기로 내려간다.
    public func setPermission(_ id: UUID, _ permission: Permission) {
        guard let index = index(of: id) else { return }
        let capped = min(permission, AgentCatalog.spec(for: session.participants[index].kind).maxPermission)
        if capped.holdsPen { demoteOtherPenHolders(except: id) }
        session.participants[index].permission = capped
        persist()
    }

    /// 웹 사용을 켜고 끈다. 다음 차례부터 적용된다.
    public func setWebAccess(_ id: UUID, _ allowed: Bool) {
        mutateParticipant(id) { $0.webAccess = allowed }
        persist()
    }

    private func demoteOtherPenHolders(except id: UUID) {
        for index in session.participants.indices
        where session.participants[index].id != id && session.participants[index].permission.holdsPen {
            session.participants[index].permission = .read
        }
    }

    // MARK: - 진행 제어

    public func start() {
        guard session.phase == .idle,
              !session.topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !session.participants.isEmpty else { return }
        // 토론 언어는 시작할 때의 화면 언어로 정하고, 끝날 때까지 바꾸지 않는다.
        session.language = Localizer.language
        store?.assignFolder(to: &session)
        session.phase = .running
        startLoop()
    }

    /// 지금 발언이 끝나면 멈춘다.
    public func pause() {
        guard session.phase == .running, isRunning else { return }
        pauseRequested = true
    }

    public func resume() {
        pauseRequested = false
        if session.phase == .paused || session.phase == .stopped {
            session.phase = .running
        }
        if session.phase == .running || session.phase == .finalizing { startLoop() }
    }

    /// 진행 중인 발언까지 즉시 끊는다.
    public func stop() {
        guard session.phase != .idle, session.phase != .done else { return }
        runTask?.cancel()
        for task in turnTasks.values { task.cancel() }
        pauseRequested = false
        session.phase = .stopped
        session.attention = nil
        persist()
    }

    /// 지금 말하고 있는 에이전트 하나만 끊고 다음 차례로 넘어간다.
    public func skipSpeaker(_ id: UUID) {
        turnTasks[id]?.cancel()
    }

    // MARK: - 사용자 개입

    /// 진행 중에 끼어든다. 각 에이전트의 다음 차례에 전달된다.
    public func interject(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        session.messages.append(Message(speakerName: L("사회자", in: session.resolvedLanguage), kind: .moderation, round: session.round, text: trimmed))
        persist()
    }

    /// 중재: 방향을 주고 토론을 더 진행한다.
    public func moderate(_ text: String, extraRounds: Int = 2) {
        interject(text)
        resumeFromAttention(extraRounds: extraRounds)
    }

    /// 결정: 구속력 있는 판결을 남기고 그 위에서 마무리하게 한다.
    public func rule(_ text: String, extraRounds: Int = 2) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        session.rulings.append(trimmed)
        session.messages.append(Message(speakerName: L("사회자", in: session.resolvedLanguage), kind: .ruling, round: session.round, text: trimmed))
        resumeFromAttention(extraRounds: extraRounds)
    }

    /// 계속: 라운드만 더 준다.
    public func continueDebate(extraRounds: Int = 2) {
        resumeFromAttention(extraRounds: extraRounds)
    }

    /// 토론을 여기서 끝내고 결과물을 쓴다. 남은 이견은 문서에 기록된다.
    public func finishNow() {
        guard !isRunning, [.needsUser, .paused, .stopped].contains(session.phase),
              !session.participants.isEmpty, session.round > 0 else { return }
        session.attention = nil
        attentionDuringFinalize = false
        session.phase = .finalizing
        systemNote(session.hasConsensus ? L("결과물을 작성합니다.", in: session.resolvedLanguage) : L("사회자가 토론을 마무리했습니다. 결과물을 작성합니다.", in: session.resolvedLanguage))
        startLoop()
    }

    public func approveDocument() {
        guard session.phase == .awaitingApproval, session.goalDocument != nil else { return }
        session.phase = .done
        systemNote(L("결과물을 승인하고 저장했습니다.", in: session.resolvedLanguage))
        persist()
    }

    public func requestRevision(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard session.phase == .awaitingApproval, !trimmed.isEmpty else { return }
        revisionRequests = [L("사회자: %@", in: session.resolvedLanguage, trimmed)]
        session.messages.append(Message(speakerName: L("사회자", in: session.resolvedLanguage), kind: .moderation, round: session.round,
                                        text: L("문서 수정 요청: %@", in: session.resolvedLanguage, trimmed)))
        session.phase = .finalizing
        startLoop()
    }

    private func resumeFromAttention(extraRounds: Int) {
        guard session.phase == .needsUser || session.phase == .paused else { return }
        if !session.isUnlimited {
            session.maxRounds = max(session.maxRounds, session.round - 1) + max(0, extraRounds)
        }
        session.attention = nil
        // 사용자가 한 번 개입한 뒤에는 쟁점 반복으로 다시 부르지 않고 라운드 한도에서만 부른다.
        repeatCheckEnabled = false
        session.phase = attentionDuringFinalize ? .finalizing : .running
        attentionDuringFinalize = false
        startLoop()
    }

    // MARK: - 진행 루프

    private func startLoop() {
        loopGeneration += 1
        let generation = loopGeneration
        let previous = runTask
        isRunning = true
        runTask = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            await self.loop()
            if generation == self.loopGeneration {
                self.runTask = nil
                self.isRunning = false
            }
        }
    }

    private func loop() async {
        while !Task.isCancelled {
            switch session.phase {
            case .running:
                await stepDebate()
            case .finalizing:
                await finalizeDocument()
            default:
                persist()
                return
            }
            persist()
        }
    }

    private func stepDebate() async {
        if pauseRequested {
            pauseRequested = false
            session.phase = .paused
            return
        }
        guard !session.participants.isEmpty else {
            session.phase = .paused
            return
        }
        if session.round == 0 {
            await openingRound()
            return
        }
        if session.hasConsensus {
            reachConsensus()
            return
        }

        let solo = session.participants.count == 1
        if session.turnIndex >= session.participants.count {
            endRound()
            return
        }
        let participant = session.participants[session.turnIndex]

        // 이미 동의했고 그 뒤로 새 발언이 없으면 차례를 건너뛴다.
        if !solo && participant.stance == .agree && !hasNews(for: participant) {
            session.turnIndex += 1
            return
        }

        spokeThisRound += 1
        let outcome = await speak(participant.id, prompt: Prompts.turn(session, for: participant, solo: solo,
                                                                       workspace: workspaceBrief(for: participant)))
        if Task.isCancelled { return }
        if let index = index(of: participant.id) { session.turnIndex = index + 1 }
        if !outcome.ok {
            attention(.agentFailed(participant.name))
            return
        }
        if session.hasConsensus {
            reachConsensus()
            return
        }
        if session.participants.count == 1 {
            session.turnIndex = 0
            session.round += 1
            attention(.soloReview)
        }
    }

    private func reachConsensus() {
        session.phase = .finalizing
        systemNote(L("참가자 전원이 합의했습니다. 결과물을 작성합니다.", in: session.resolvedLanguage))
    }

    private func openingRound() async {
        session.round = 1
        let solo = session.participants.count == 1
        let base = session.messages.count

        var placeholders: [(participant: UUID, message: UUID)] = []
        for participant in session.participants {
            let message = Message(participantID: participant.id, speakerName: participant.name,
                                  kind: .statement, round: 1, text: "", isStreaming: true)
            session.messages.append(message)
            placeholders.append((participant.id, message.id))
            live[participant.id] = .waiting
        }

        // 서로의 답을 보지 않고 동시에 첫 입장을 쓴다.
        var failedNames: [String] = []
        await withTaskGroup(of: (UUID, Bool).self) { group in
            for item in placeholders {
                group.addTask { @MainActor in
                    // 파일을 읽을 수 있는지에 따라 안내가 달라 참가자마다 따로 만든다.
                    let brief = self.participant(item.participant).flatMap { self.workspaceBrief(for: $0) }
                    let prompt = Prompts.opening(self.session, solo: solo, workspace: brief)
                    let outcome = await self.speak(item.participant, prompt: prompt, placeholder: item.message,
                                                   mode: solo ? .debate : .opening)
                    return (item.participant, outcome.ok)
                }
            }
            for await (id, ok) in group where !ok {
                if let name = self.participant(id)?.name { failedNames.append(name) }
            }
        }
        if Task.isCancelled { return }

        for index in session.participants.indices { session.participants[index].lastSeenIndex = base }
        session.round = 2
        session.turnIndex = 0
        spokeThisRound = 0
        raisedThisRound = [:]

        if let name = failedNames.first {
            attention(.agentFailed(name))
        } else if solo {
            attention(.soloReview)
        } else if session.roundLimitReached {
            attention(.maxRounds)
        }
    }

    private func endRound() {
        var repeated = false
        if repeatCheckEnabled {
            for (id, issues) in raisedThisRound {
                if let before = raisedLastRound[id], !before.isDisjoint(with: issues) { repeated = true }
            }
        }
        let nobodySpoke = spokeThisRound == 0
        raisedLastRound = raisedThisRound
        raisedThisRound = [:]
        spokeThisRound = 0
        session.round += 1
        session.turnIndex = 0

        if session.roundLimitReached || nobodySpoke {
            attention(.maxRounds)
        } else if repeated {
            attention(.repeatedIssues)
        }
    }

    private func attention(_ reason: AttentionReason) {
        attentionDuringFinalize = session.phase == .finalizing
        session.phase = .needsUser
        session.attention = reason
    }

    private func hasNews(for participant: Participant) -> Bool {
        let start = min(max(participant.lastSeenIndex, 0), session.messages.count)
        return session.messages[start...].contains { message in
            message.participantID != participant.id
                && (message.kind == .statement || message.kind == .moderation || message.kind == .ruling)
        }
    }

    // MARK: - 결과물

    private func finalizeDocument() async {
        guard let scribe = session.participants.first(where: { $0.id == session.scribeID }) ?? session.participants.first else {
            session.phase = .stopped
            return
        }
        let isRevision = !revisionRequests.isEmpty
        let prompt = isRevision ? Prompts.revise(requests: revisionRequests, language: session.resolvedLanguage) : Prompts.finalDocument(session)
        revisionRequests = []

        let draft = await speak(scribe.id, prompt: prompt, kind: .document, expectsVerdict: false, mode: .none)
        if Task.isCancelled { return }
        guard draft.ok, !draft.interrupted, !draft.text.isEmpty else {
            attention(.agentFailed(scribe.name))
            return
        }
        session.goalDocument = Self.cleanDocument(draft.text)

        // 처음 쓴 문서는 나머지 참가자가 한 번 확인한다.
        if !isRevision && session.participants.count > 1 {
            var requests: [String] = []
            for reviewer in session.participants where reviewer.id != scribe.id {
                let review = await speak(reviewer.id, prompt: Prompts.review(document: session.goalDocument ?? "", language: session.resolvedLanguage),
                                         mode: .none)
                if Task.isCancelled { return }
                if review.verdict?.status == .object {
                    requests += (review.verdict?.openIssues ?? []).map { "\(reviewer.name): \($0)" }
                }
            }
            if !requests.isEmpty {
                let revised = await speak(scribe.id, prompt: Prompts.revise(requests: requests, language: session.resolvedLanguage), kind: .document,
                                          expectsVerdict: false, mode: .none)
                if Task.isCancelled { return }
                if revised.ok, !revised.interrupted, !revised.text.isEmpty {
                    session.goalDocument = Self.cleanDocument(revised.text)
                }
            }
        }
        session.phase = .awaitingApproval
    }

    /// 모델이 문서를 코드 블록으로 감쌌으면 벗긴다.
    static func cleanDocument(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.hasPrefix("```") {
            var lines = result.components(separatedBy: "\n")
            lines.removeFirst()
            if let last = lines.last, last.trimmingCharacters(in: .whitespaces) == "```" { lines.removeLast() }
            result = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return result
    }

    // MARK: - 한 차례 발언

    private enum VerdictMode { case opening, debate, none }

    private struct TurnOutcome {
        var ok: Bool
        var interrupted: Bool = false
        var verdict: Verdict? = nil
        var text: String = ""
    }

    private final class TextBox { var text = "" }

    private func speak(_ id: UUID, prompt: String, kind: MessageKind = .statement, placeholder: UUID? = nil,
                       expectsVerdict: Bool = true, mode: VerdictMode = .debate) async -> TurnOutcome {
        guard let participant = participant(id) else { return TurnOutcome(ok: false) }

        let messageID: UUID
        if let placeholder {
            messageID = placeholder
        } else {
            let message = Message(participantID: id, speakerName: participant.name, kind: kind,
                                  round: session.round, text: "", isStreaming: true)
            session.messages.append(message)
            messageID = message.id
        }
        live[id] = .waiting
        let box = TextBox()

        do {
            let final = try await runAdapter(for: id, prompt: prompt) { [weak self] event in
                guard let self else { return }
                switch event {
                case .textDelta(let delta):
                    box.text += delta
                    self.live[id] = .speaking
                    self.updateMessage(messageID) { message in
                        message.text = expectsVerdict ? VerdictParser.streamingDisplay(box.text) : box.text
                        message.activity = nil
                    }
                case .activity(let note):
                    self.updateMessage(messageID) { $0.activity = note }
                case .finished, .usage, .session:
                    break
                }
            }

            var display = final.trimmingCharacters(in: .whitespacesAndNewlines)
            var verdict: Verdict?
            if expectsVerdict {
                (display, verdict) = VerdictParser.parse(final)
                if verdict == nil {
                    // 판정 블록이 빠졌으면 한 번만 다시 받는다.
                    if let retry = try? await runAdapter(for: id, prompt: Prompts.verdictRetry(language: session.resolvedLanguage), onEvent: { _ in }) {
                        verdict = VerdictParser.parse(retry).verdict
                    }
                }
            }
            if display.isEmpty && verdict == nil {
                throw AdapterError(L("빈 응답을 받았습니다", in: session.resolvedLanguage))
            }

            updateMessage(messageID) { message in
                message.text = display
                message.verdict = verdict
                message.isStreaming = false
                message.activity = nil
            }
            switch mode {
            case .opening: applyOpening(verdict, to: id)
            case .debate: apply(verdict, to: id)
            case .none: break
            }
            if mode != .opening {
                let count = session.messages.count
                mutateParticipant(id) { $0.lastSeenIndex = count }
            }
            live[id] = .idle
            return TurnOutcome(ok: true, verdict: verdict, text: display)
        } catch {
            let interrupted = error is CancellationError || Task.isCancelled
            let shown = expectsVerdict ? VerdictParser.streamingDisplay(box.text) : box.text
            let note = interrupted ? L("(중단됨)", in: session.resolvedLanguage) : "⚠︎ \(error.localizedDescription)"
            updateMessage(messageID) { message in
                message.text = shown.isEmpty ? note : shown + "\n\n" + note
                message.isStreaming = false
                message.activity = nil
            }
            live[id] = interrupted ? .idle : .failed
            return TurnOutcome(ok: interrupted, interrupted: interrupted)
        }
    }

    private func runAdapter(for id: UUID, prompt: String,
                            onEvent: @escaping @MainActor (AgentEvent) -> Void) async throws -> String {
        guard let participant = participant(id) else { throw AdapterError(L("참가자를 찾지 못했습니다", in: session.resolvedLanguage)) }
        let request = makeRequest(participant, prompt: prompt)
        let adapter = adapters.adapter(for: participant.kind)

        let task = Task { @MainActor () throws -> String in
            var final = ""
            for try await event in adapter.run(request) {
                switch event {
                case .finished(let text):
                    final = text
                case .usage(let used):
                    self.mutateParticipant(id) { $0.usage = ($0.usage ?? .zero) + used }
                case .session(let conversationID):
                    // 대화 ID를 에이전트가 정하는 경우, 받아 두었다가 다음 차례에 이어 쓴다.
                    self.mutateParticipant(id) { $0.cliSessionID = conversationID }
                default:
                    onEvent(event)
                }
            }
            try Task.checkCancellation()
            return final
        }
        turnTasks[id] = task
        defer { turnTasks[id] = nil }
        let final = try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }

        mutateParticipant(id) { p in
            p.privateLog.append(ChatTurn(role: "user", content: prompt))
            p.privateLog.append(ChatTurn(role: "assistant", content: final))
            p.hasStarted = true
        }
        return final
    }

    /// 작업 폴더가 있으면 그 개요를 만든다. 가릴 파일과 덩치 큰 부속 폴더는 목록에서 뺀다.
    func workspaceBrief(for participant: Participant) -> WorkspaceBrief? {
        guard let url = workFolderURL else { return nil }
        let skip: Set<String> = [".git", ".venv", "venv", "node_modules", ".build", "build", "dist",
                                 "__pycache__", ".pytest_cache", ".DS_Store", ".idea", ".vscode"]
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        let entries = names.filter { name in
            !skip.contains(name) && !Self.matchesAny(name, patterns: runtime.protectedPatterns)
        }.sorted().prefix(60).map { name -> String in
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: url.appendingPathComponent(name).path, isDirectory: &isDir)
            return isDir.boolValue ? name + "/" : name
        }
        var brief = WorkspaceBrief(name: url.lastPathComponent, path: url.path, entries: Array(entries),
                                   canRead: canReadWorkspace(participant), canEdit: participant.permission.holdsPen,
                                   canRun: participant.permission == .run,
                                   runnerName: session.participants.first { $0.permission == .run && $0.id != participant.id }?.name)
        if brief.canRead && AgentCatalog.spec(for: participant.kind).needsFileListing {
            brief.files = WorkspaceScan.fileListing(in: url, patterns: runtime.protectedPatterns)
        }
        return brief
    }

    /// 이 참가자가 작업 폴더의 파일을 실제로 읽을 수 있는지.
    public func canReadWorkspace(_ participant: Participant) -> Bool {
        workFolderURL != nil && participant.permission >= .read
            && AgentCatalog.spec(for: participant.kind).maxPermission >= .read
    }

    private var workFolderURL: URL? {
        guard let folder = session.workFolder, !folder.isEmpty else { return nil }
        return URL(fileURLWithPath: (folder as NSString).expandingTildeInPath, isDirectory: true)
    }

    static func matchesAny(_ name: String, patterns: [String]) -> Bool {
        WorkspaceScan.matchesAny(name, patterns: patterns)
    }

    private func makeRequest(_ participant: Participant, prompt: String) -> TurnRequest {
        let cwd: URL
        // 파일 도구가 없는 종류의 에이전트는 작업 폴더에서 띄우지 않는다.
        if let folder = workFolderURL, AgentCatalog.spec(for: participant.kind).maxPermission >= .read {
            cwd = folder
        } else {
            // 작업 폴더가 없으면 빈 폴더에서 실행해 파일 접근 자체를 없앤다.
            cwd = runtime.scratchRoot.appendingPathComponent(session.id.uuidString, isDirectory: true)
            try? FileManager.default.createDirectory(at: cwd, withIntermediateDirectories: true)
        }
        var request = TurnRequest(kind: participant.kind, model: participant.model, permission: participant.permission,
                                  cliSessionID: participant.cliSessionID, isFirstTurn: !participant.hasStarted,
                                  prompt: prompt,
                                  rules: Prompts.rules(for: participant, hasWorkspace: workFolderURL != nil,
                                                       language: session.resolvedLanguage),
                                  history: participant.privateLog,
                                  cwd: cwd, executable: runtime.executables[participant.kind],
                                  environment: runtime.environment, ollamaURL: runtime.ollamaURL)
        request.protectedPatterns = runtime.protectedPatterns
        request.webAccess = participant.webAccess
        request.language = session.resolvedLanguage
        return request
    }

    // MARK: - 판정 반영

    private func applyOpening(_ verdict: Verdict?, to id: UUID) {
        mutateParticipant(id) { p in
            p.stance = verdict?.proposal == nil ? .none : .drafted
            p.openIssues = []
        }
    }

    private func apply(_ verdict: Verdict?, to id: UUID) {
        guard let index = index(of: id) else { return }
        guard let verdict else {
            session.participants[index].stance = .none
            return
        }

        func adopt(_ proposal: String) {
            session.currentProposal = proposal
            session.proposalAuthor = session.participants[index].name
            for other in session.participants.indices where other != index {
                session.participants[other].stance = .none
                session.participants[other].openIssues = []
            }
            session.participants[index].stance = .agree
            session.participants[index].openIssues = verdict.openIssues
        }

        func object() {
            session.participants[index].stance = .object
            session.participants[index].openIssues = verdict.openIssues
            let normalized = Set(verdict.openIssues.map(Self.normalizeIssue))
            raisedThisRound[id, default: []].formUnion(normalized)
        }

        switch verdict.status {
        case .propose:
            if let proposal = verdict.proposal { adopt(proposal) } else { object() }
        case .agree:
            if session.currentProposal != nil {
                session.participants[index].stance = .agree
                session.participants[index].openIssues = []
            } else if let proposal = verdict.proposal {
                adopt(proposal)
            } else {
                session.participants[index].stance = .none
            }
        case .object:
            object()
        }
    }

    static func normalizeIssue(_ issue: String) -> String {
        issue.lowercased().filter { !$0.isWhitespace && !$0.isPunctuation }
    }

    // MARK: - 도우미

    private func index(of id: UUID) -> Int? { session.participants.firstIndex { $0.id == id } }
    private func participant(_ id: UUID) -> Participant? { session.participants.first { $0.id == id } }

    private func mutateParticipant(_ id: UUID, _ change: (inout Participant) -> Void) {
        guard let index = index(of: id) else { return }
        change(&session.participants[index])
    }

    private func updateMessage(_ id: UUID, _ change: (inout Message) -> Void) {
        // 최근 발언일 가능성이 높아 뒤에서부터 찾는다.
        guard let index = session.messages.lastIndex(where: { $0.id == id }) else { return }
        change(&session.messages[index])
    }

    private func systemNote(_ text: String) {
        session.messages.append(Message(speakerName: "Parley", kind: .system, round: session.round, text: text))
    }

    private func persist() {
        store?.save(session)
    }
}
