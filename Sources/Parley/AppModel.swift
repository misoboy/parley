import SwiftUI
import ParleyCore

/// 앱 전체 상태: 설정, 감지된 에이전트, 열려 있는 토론.
@MainActor
@Observable
final class AppModel {
    var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            settings.save()
            if settings.appearance != oldValue.appearance { applyAppearance() }
            if settings.language != oldValue.language { applyLanguage() }
            // 가릴 파일 목록 같은 값은 진행 중인 토론에도 바로 반영한다.
            if settings.protectedPatterns != oldValue.protectedPatterns {
                for engine in engines.values { engine.runtime.protectedPatterns = settings.protectedPatterns }
            }
        }
    }
    private(set) var detected: [DetectedAgent] = []
    private(set) var isDetecting = false
    private(set) var hasDetectedOnce = false
    private(set) var engine: DebateEngine
    private(set) var summaries: [SessionSummary] = []

    @ObservationIgnored let store = SessionStore()
    @ObservationIgnored private var searchPaths: [String] = []
    /// 화면을 바꿔도 진행 중인 토론이 끊기지 않게 엔진을 들고 있는다.
    @ObservationIgnored private var engines: [UUID: DebateEngine] = [:]

    init() {
        let loaded = AppSettings.load()
        settings = loaded
        // 첫 화면과 첫 토론이 고른 언어로 만들어지도록 엔진보다 먼저 정한다.
        Localizer.language = Self.resolvedLanguage(for: loaded)
        language = Localizer.language
        engine = DebateEngine(session: Session(maxRounds: loaded.maxRounds), store: store)
        engines[engine.session.id] = engine
        store.makeDefaultRootPrivate()
        refreshSessions()
        Task { [weak self] in
            await self?.detect()
            self?.addDefaultAgentIfNeeded()
        }
    }

    // MARK: 언어

    /// 지금 화면 언어. 바뀌면 화면 전체를 다시 그린다 (`ContentView`가 이 값을 id로 쓴다).
    private(set) var language: Language = .korean

    /// 개발용 훅 `PARLEY_LANG=en|ko`가 있으면 저장된 설정보다 먼저 따른다.
    private static func resolvedLanguage(for settings: AppSettings) -> Language {
        if let forced = ProcessInfo.processInfo.environment["PARLEY_LANG"], let language = Language(rawValue: forced) {
            return language
        }
        return Localizer.resolve(settings.language)
    }

    func applyLanguage() {
        Localizer.language = Self.resolvedLanguage(for: settings)
        language = Localizer.language
    }

    // MARK: 테마

    /// 고른 테마를 모든 창에 적용한다. 시스템 설정을 따를 때는 지정을 푼다.
    func applyAppearance() {
        // 개발용 훅으로 어둡게 띄웠으면 그대로 둔다.
        if ProcessInfo.processInfo.environment["PARLEY_DARK"] != nil { return }
        switch settings.appearance {
        case .system: NSApp?.appearance = nil
        case .light: NSApp?.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp?.appearance = NSAppearance(named: .darkAqua)
        }
    }

    // MARK: 감지

    func detect() async {
        guard !isDetecting else { return }
        isDetecting = true
        if searchPaths.isEmpty { searchPaths = await AgentDetector.resolveSearchPaths() }
        var overrides: [AgentKind: String] = [:]
        for kind in AgentKind.allCases {
            if let path = settings.commandOverride(for: kind) { overrides[kind] = path }
        }
        let detector = AgentDetector(searchPaths: searchPaths, overrides: overrides, ollamaURL: settings.ollamaURL)
        detected = await detector.detectAll()
        for engine in engines.values { engine.runtime = makeRuntime() }
        isDetecting = false
        hasDetectedOnce = true
    }

    private func makeRuntime() -> EngineRuntime {
        var executables: [AgentKind: String] = [:]
        for agent in detected { if let path = agent.path { executables[agent.kind] = path } }
        return EngineRuntime(executables: executables,
                             environment: ProcessRunner.childEnvironment(path: searchPaths.joined(separator: ":")),
                             ollamaURL: settings.ollamaURL,
                             protectedPatterns: settings.protectedPatterns)
    }

    func agent(for kind: AgentKind) -> DetectedAgent? { detected.first { $0.kind == kind } }

    // MARK: 작업 폴더

    func setWorkFolder(_ path: String?) {
        engine.setWorkFolder(path)
        if let path { settings.noteWorkFolder(path) }
    }

    func pickWorkFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = L("선택")
        panel.message = L("에이전트가 읽고 토론할 작업 폴더를 고르세요")
        if panel.runModal() == .OK, let url = panel.url { setWorkFolder(url.path) }
    }

    /// 최근 폴더 중 아직 있는 것만.
    var recentWorkFolders: [String] {
        settings.recentWorkFolders.filter { FileManager.default.fileExists(atPath: $0) }
    }

    // MARK: 세션

    func refreshSessions() {
        summaries = store.list()
    }

    func newSession() {
        let fresh = DebateEngine(session: Session(maxRounds: settings.maxRounds), store: store, runtime: makeRuntime())
        engines[fresh.session.id] = fresh
        engine = fresh
        addDefaultAgentIfNeeded()
        refreshSessions()
    }

    func open(_ summary: SessionSummary) {
        if let cached = engines[summary.sessionID] {
            engine = cached
            return
        }
        guard let session = store.load(summary.folderName) else { return }
        let loaded = DebateEngine(session: session, store: store, runtime: makeRuntime())
        engines[session.id] = loaded
        engine = loaded
    }

    func delete(_ summary: SessionSummary) {
        if let cached = engines[summary.sessionID] {
            cached.stop()
            engines[summary.sessionID] = nil
        }
        store.delete(summary.folderName)
        if engine.session.id == summary.sessionID { newSession() }
        refreshSessions()
    }

    // MARK: 참가자 추가

    /// 처음에는 쓸 수 있는 에이전트 하나만 올려 둔다.
    private func addDefaultAgentIfNeeded() {
        guard engine.session.phase == .idle, engine.session.participants.isEmpty,
              let first = detected.first(where: { $0.status == .ready }) else { return }
        addAgent(first)
    }

    func addAgent(_ agent: DetectedAgent, model: String? = nil) {
        let label = agent.spec.label
        let sameKind = engine.session.participants.filter { $0.kind == agent.kind }.count
        let name = sameKind == 0 ? label : "\(label) \(sameKind + 1)"
        var chosen = model ?? settings.defaultModel(for: agent.kind)
        // 모델을 꼭 지정해야 하는 에이전트는 첫 모델을 쓴다.
        if chosen == nil && agent.kind == .ollama { chosen = agent.models.first }
        let participant = Participant(kind: agent.kind, name: name, model: chosen,
                                      permission: settings.defaultPermission(for: agent.kind))
        engine.addParticipant(participant)
    }
}
