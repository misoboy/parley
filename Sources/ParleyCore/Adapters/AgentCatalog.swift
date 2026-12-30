import Foundation

/// 앱이 아는 에이전트 한 종류의 정의. 새 에이전트는 여기 한 줄과 어댑터 하나로 추가한다.
public struct AgentSpec: Sendable {
    public let kind: AgentKind
    public let label: String
    /// 실행 파일 이름 후보.
    public let binaries: [String]
    /// 이 맥에서 실제로 돌려 확인한 어댑터인지.
    public let verified: Bool
    public let maxPermission: Permission
    /// 에이전트에게 물어볼 수 없을 때 보여 줄 모델 목록.
    public let staticModels: [String]
    public let installHint: String
    public let loginHint: String
    /// 모델 ID를 사람이 읽기 좋은 이름으로 바꾼 표. 없는 ID는 그대로 보여 준다.
    public var modelLabels: [String: String] = [:]
    /// 실행 권한을 줄 때 사용자에게 보여 줄 안내.
    public var runNote: String = ""
    /// 폴더를 나열하거나 검색하는 도구가 없어, 파일 목록을 글로 넘겨줘야 하는지.
    public var needsFileListing = false
    /// 권한 제한을 지킬 수 없어 막아 둔 에이전트면 그 이유.
    public var blockedNote: String?
}

public enum AgentCatalog {
    /// 안내 글이 지금 언어로 나오도록 부를 때마다 새로 만든다. 한 번 만들어 두면 언어를 바꿔도 그대로 남는다.
    public static var all: [AgentSpec] { [
        // 별칭은 늘 그 계열의 최신 버전을 가리키고, 전체 ID는 버전을 고정한다. (2026-12-12 실행 확인)
        AgentSpec(kind: .claude, label: "Claude", binaries: ["claude"], verified: true,
                  maxPermission: .run,
                  staticModels: ["fable", "opus", "sonnet", "haiku",
                                 "claude-fable-5-2", "claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5"],
                  installHint: "curl -fsSL https://claude.ai/install.sh | bash",
                  loginHint: L("터미널에서 claude 를 실행한 뒤 /login"),
                  modelLabels: ["fable": L("Fable 최신"), "opus": L("Opus 최신"), "sonnet": L("Sonnet 최신"), "haiku": L("Haiku 최신"),
                                "claude-fable-5-2": "Fable 5.2", "claude-opus-5-5": "Opus 5.5",
                                "claude-sonnet-5-5": "Sonnet 5.5", "claude-haiku-5-5": "Haiku 5.5"],
                  runNote: L("Claude의 명령은 샌드박스 안에서 돕니다. 작업 폴더 밖에는 쓰지 못하고, 폴더 안의 가려 둔 파일(.env 등)은 읽지 못하며, 명령의 네트워크 접속은 막혀 있습니다. 그래서 패키지 설치나 외부 API 호출이 필요한 명령은 실패합니다. 다만 폴더 밖의 파일을 명령으로 읽는 것은 막지 못합니다 (~/.ssh 같은 몇 곳만 가립니다). 폴더 안의 코드는 고칠 수 있으니, 실제로 돌아가는 서비스의 폴더라면 사본에서 하는 편이 안전합니다.")),
        // 모델 목록은 `agy models` 로 받아 온다.
        AgentSpec(kind: .antigravity, label: "Antigravity", binaries: ["agy", "antigravity"], verified: true,
                  maxPermission: .run, staticModels: [],
                  installHint: L("https://antigravity.google 에서 설치한 뒤 agy install"),
                  loginHint: L("터미널에서 agy login"),
                  runNote: L("Antigravity의 명령은 샌드박스 안에서 돕니다. 작업 폴더와 임시 폴더 밖에는 쓰지 못하고, 명령의 네트워크 접속은 막혀 있으며, 지금 폴더에 있는 가린 파일(.env 등)은 읽지 못합니다. 다만 폴더 밖의 파일을 명령으로 읽는 것은 막지 못합니다 (~/.ssh 같은 몇 곳만 가립니다). 폴더 안의 코드는 고칠 수 있으니, 실제로 돌아가는 서비스의 폴더라면 사본에서 하는 편이 안전합니다."),
                  needsFileListing: true),
        AgentSpec(kind: .grok, label: "Grok", binaries: ["grok"], verified: false,
                  maxPermission: .run, staticModels: [],
                  installHint: L("https://x.ai/cli 의 설치 안내를 따르세요"),
                  loginHint: L("터미널에서 grok login"),
                  runNote: L("Grok은 이 맥에서 아직 실행으로 확인하지 못했습니다. 문서대로라면 명령이 작업 폴더 샌드박스 안에서 돌지만, 가려 둔 파일을 명령으로 읽는 것까지 막히는지는 확인되지 않았습니다. 키가 든 폴더에서는 쓰지 않는 편이 안전합니다.")),
        AgentSpec(kind: .ollama, label: "Ollama", binaries: ["ollama"], verified: true,
                  maxPermission: .talk, staticModels: [],
                  installHint: L("https://ollama.com/download 에서 설치"),
                  loginHint: L("터미널에서 ollama serve 또는 Ollama 앱 실행")),
        // 가릴 파일 규칙을 걸 방법을 확인하지 못해, 검증 전까지는 작업 폴더를 보여 주지 않는다.
        AgentSpec(kind: .gemini, label: "Gemini", binaries: ["gemini"], verified: false,
                  maxPermission: .talk, staticModels: ["gemini-3-pro", "gemini-3-flash"],
                  installHint: "npm install -g @google/gemini-cli",
                  loginHint: L("터미널에서 gemini 를 실행해 로그인")),
        AgentSpec(kind: .codex, label: "Codex", binaries: ["codex"], verified: false,
                  maxPermission: .talk, staticModels: [],
                  installHint: "npm install -g @openai/codex",
                  loginHint: L("터미널에서 codex login"),
                  // 읽기 전용 샌드박스도 디스크 전체를 읽을 수 있어 "대화만"을 지킨다고 볼 수 없다.
                  blockedNote: L("Codex는 대화만 권한에서도 파일을 읽을 수 있어, 제한을 확인할 때까지 막아 두었습니다")),
    ] }

    public static func spec(for kind: AgentKind) -> AgentSpec {
        all.first { $0.kind == kind }!
    }

    /// 화면에 보여 줄 모델 이름.
    public static func modelLabel(_ id: String, kind: AgentKind, detected: [String: String] = [:]) -> String {
        detected[id] ?? spec(for: kind).modelLabels[id] ?? id
    }
}
