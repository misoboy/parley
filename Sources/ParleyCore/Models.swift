import Foundation

// MARK: - 에이전트 종류와 권한

public enum AgentKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case claude, antigravity, grok, ollama, gemini, codex
    public var id: String { rawValue }
}

/// 에이전트에게 허용하는 범위. 뒤로 갈수록 넓다.
/// 웹 검색은 따로 고르지 않는다. 도구를 쓸 수 있는 단계(읽기부터)에는 늘 들어 있다.
public enum Permission: String, Codable, CaseIterable, Sendable, Comparable {
    case talk   // 도구 없음
    case read   // 웹 검색, 작업 폴더 읽기와 검색
    case edit   // 읽기 + 파일 수정
    case run    // 편집 + 작업 폴더에서 명령 실행

    /// 예전 저장분의 "readWeb"은 읽기로 합쳤다. 모르는 값은 가장 좁은 단계로 읽는다.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Permission(rawValue: raw) ?? (raw == "readWeb" ? .read : .talk)
    }

    public var label: String {
        switch self {
        case .talk: return L("대화만")
        case .read: return L("읽기")
        case .edit: return L("편집")
        case .run: return L("실행")
        }
    }

    public var detail: String {
        switch self {
        case .talk: return L("도구 없이 아는 것만으로 말합니다")
        case .read: return L("웹을 검색하고 작업 폴더를 읽습니다")
        case .edit: return L("읽기에 더해 작업 폴더의 파일을 고칩니다")
        case .run: return L("편집에 더해 작업 폴더에서 명령을 실행합니다")
        }
    }

    /// 폴더를 바꿀 수 있는 단계. 한 토론에 한 참가자만 가진다.
    public var holdsPen: Bool { self >= .edit }

    private var rank: Int {
        switch self {
        case .talk: return 0
        case .read: return 1
        case .edit: return 2
        case .run: return 3
        }
    }

    public static func < (lhs: Permission, rhs: Permission) -> Bool { lhs.rank < rhs.rank }
}

// MARK: - 참가자

public enum Stance: String, Codable, Sendable {
    case none      // 아직 입장 없음
    case drafted   // 1라운드 독자 초안을 냄
    case agree     // 현재 기준 합의안에 동의
    case object    // 쟁점이 남음
}

public struct Participant: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var kind: AgentKind
    public var name: String
    public var model: String?
    /// 역할 한 줄. 예: "반대 입장에서 허점을 찾는다". 비어 있으면 일반 참가자.
    public var role: String
    public var permission: Permission
    /// 웹을 끈 참가자만 true. 예전 기록에는 없어서 nil이면 켜진 것으로 본다.
    private var webDisabled: Bool?
    public var webAccess: Bool {
        get { webDisabled != true }
        set { webDisabled = newValue ? nil : true }
    }
    /// 에이전트 CLI 쪽 대화 세션 ID. 차례마다 이어서 쓴다.
    public var cliSessionID: String
    public var hasStarted: Bool
    public var colorIndex: Int
    public var stance: Stance
    public var openIssues: [String]
    /// 이 참가자가 마지막으로 본 발언 위치. 다음 차례에는 그 뒤의 발언만 전달한다.
    public var lastSeenIndex: Int
    /// 이 참가자와 주고받은 글. 세션을 스스로 기억하지 못하는 에이전트에게 다시 넘긴다.
    public var privateLog: [ChatTurn]
    /// 이 토론에서 지금까지 쓴 토큰. 에이전트가 알려 주지 않으면 nil.
    public var usage: TokenUsage?

    public init(kind: AgentKind, name: String, model: String? = nil, role: String = "",
                permission: Permission = .read, webAccess: Bool = true, colorIndex: Int = 0) {
        self.id = UUID()
        self.kind = kind
        self.name = name
        self.model = model
        self.role = role
        self.permission = permission
        self.webDisabled = webAccess ? nil : true
        self.cliSessionID = UUID().uuidString.lowercased()
        self.hasStarted = false
        self.colorIndex = colorIndex
        self.stance = .none
        self.openIssues = []
        self.lastSeenIndex = 0
        self.privateLog = []
    }
}

// MARK: - 발언

public struct Verdict: Codable, Sendable, Equatable {
    public enum Status: String, Codable, Sendable { case propose, agree, object }
    public var status: Status
    public var proposal: String?
    public var openIssues: [String]

    public init(status: Status, proposal: String? = nil, openIssues: [String] = []) {
        self.status = status
        self.proposal = proposal
        self.openIssues = openIssues
    }
}

public enum MessageKind: String, Codable, Sendable {
    case statement   // 에이전트 발언
    case moderation  // 사용자의 끼어들기나 중재
    case ruling      // 사용자의 구속력 있는 결정
    case system      // 앱이 남기는 안내
    case document    // 결과물 초안
}

public struct Message: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    /// 에이전트 발언이면 참가자 ID, 사용자나 앱이면 nil.
    public var participantID: UUID?
    public var speakerName: String
    public var kind: MessageKind
    public var round: Int
    public var text: String
    public var verdict: Verdict?
    public var date: Date
    public var isStreaming: Bool
    /// 도구 사용 등 진행 표시. 저장하지 않아도 되는 부가 정보.
    public var activity: String?

    public init(participantID: UUID? = nil, speakerName: String, kind: MessageKind, round: Int,
                text: String, verdict: Verdict? = nil, isStreaming: Bool = false) {
        self.id = UUID()
        self.participantID = participantID
        self.speakerName = speakerName
        self.kind = kind
        self.round = round
        self.text = text
        self.verdict = verdict
        self.date = Date()
        self.isStreaming = isStreaming
        self.activity = nil
    }
}

/// 에이전트에게 알려 줄 작업 폴더 개요.
public struct WorkspaceBrief: Sendable, Equatable {
    public var name: String
    public var path: String
    /// 맨 위 항목 이름. 폴더는 끝에 / 가 붙는다.
    public var entries: [String]
    /// 이 참가자가 파일을 읽을 수 있는지.
    public var canRead: Bool
    public var canEdit: Bool
    /// 이 참가자가 명령을 실행할 수 있는지.
    public var canRun: Bool
    /// 명령을 실행할 수 있는 다른 참가자의 이름. 없으면 nil.
    public var runnerName: String?
    /// 폴더를 스스로 나열하지 못하는 에이전트에게 주는 파일 목록(상대 경로). 필요 없으면 비어 있다.
    public var files: [String] = []

    public init(name: String, path: String, entries: [String], canRead: Bool, canEdit: Bool = false,
                canRun: Bool = false, runnerName: String? = nil) {
        self.name = name
        self.path = path
        self.entries = entries
        self.canRead = canRead
        self.canEdit = canEdit
        self.canRun = canRun
        self.runnerName = runnerName
    }
}

// MARK: - 세션

public enum SessionPhase: String, Codable, Sendable {
    case idle              // 시작 전
    case running           // 토론 중
    case paused            // 사용자가 멈춤
    case needsUser         // 사용자의 중재나 결정이 필요
    case finalizing        // 결과물 작성 중
    case awaitingApproval  // 결과물 승인 대기
    case done              // 저장 완료
    case stopped           // 사용자가 중단
}

/// 사용자를 부른 이유.
public enum AttentionReason: Codable, Sendable, Equatable {
    case maxRounds            // 최대 라운드에 닿음
    case repeatedIssues       // 같은 쟁점이 반복됨
    case soloReview           // 에이전트 1개: 사용자 검토 차례
    case agentFailed(String)  // 에이전트 실행 실패

    public var title: String {
        switch self {
        case .maxRounds: return L("정해 둔 라운드 안에 합의하지 못했어요")
        case .repeatedIssues: return L("같은 쟁점이 반복되고 있어요")
        case .soloReview: return L("합의안을 검토해 주세요")
        case .agentFailed(let name): return L("%@ 실행에 실패했어요", name)
        }
    }
}

public struct Session: Identifiable, Codable, Sendable {
    public var id: UUID
    public var topic: String
    public var background: String
    public var workFolder: String?
    public var participants: [Participant]
    public var messages: [Message]
    public var phase: SessionPhase
    public var attention: AttentionReason?
    /// 0이면 아직 시작 전. 1라운드는 독립 의견.
    public var round: Int
    /// 0이면 라운드 제한 없음.
    public var maxRounds: Int
    /// 현재 라운드에서 다음에 말할 참가자 위치.
    public var turnIndex: Int
    public var currentProposal: String?
    public var proposalAuthor: String?
    public var rulings: [String]
    public var goalDocument: String?
    public var scribeID: UUID?
    public var createdAt: Date
    /// 저장 폴더 이름 (~/Documents/Parley 아래).
    public var folderName: String?
    /// 토론에 쓰는 언어. 에이전트에게 보내는 규칙과 결과물의 언어가 된다. 예전 기록에는 없고, 없으면 한국어다.
    public var language: Language?
    public var resolvedLanguage: Language { language ?? .korean }

    public init(topic: String = "", background: String = "", workFolder: String? = nil,
                participants: [Participant] = [], maxRounds: Int = 4) {
        self.id = UUID()
        self.topic = topic
        self.background = background
        self.workFolder = workFolder
        self.participants = participants
        self.messages = []
        self.phase = .idle
        self.attention = nil
        self.round = 0
        self.maxRounds = maxRounds
        self.turnIndex = 0
        self.currentProposal = nil
        self.proposalAuthor = nil
        self.rulings = []
        self.goalDocument = nil
        self.scribeID = nil
        self.createdAt = Date()
        self.language = Localizer.language
        self.folderName = nil
    }

    public var isUnlimited: Bool { maxRounds <= 0 }
    /// 정해 둔 라운드를 넘겼는지. 무제한이면 넘기는 일이 없다.
    public var roundLimitReached: Bool { !isUnlimited && round > maxRounds }

    /// 참가자 전체의 토큰 사용량. 아무도 알려 주지 않았으면 nil.
    public var totalUsage: TokenUsage? {
        let known = participants.compactMap(\.usage)
        return known.isEmpty ? nil : known.reduce(.zero, +)
    }

    public var hasConsensus: Bool {
        participants.count >= 2 && currentProposal != nil && participants.allSatisfy { $0.stance == .agree }
    }

    /// 아직 풀리지 않은 쟁점을 참가자별로 모은다.
    public var openIssuesByParticipant: [(name: String, issues: [String])] {
        participants.filter { !$0.openIssues.isEmpty }.map { ($0.name, $0.openIssues) }
    }
}
