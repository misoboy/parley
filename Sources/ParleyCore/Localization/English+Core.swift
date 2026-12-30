/// 어댑터, 저장, 설정, 프로세스 실행의 문구.
extension EnglishTable {
    static let core: KeyValuePairs<String, String> = [
        // AgentCatalog.swift: 로그인과 설치 안내. 명령은 그대로 두고 둘레의 말만 옮긴다.
        "터미널에서 claude 를 실행한 뒤 /login": "Run claude in a terminal, then /login",
        "https://antigravity.google 에서 설치한 뒤 agy install": "Install from https://antigravity.google, then run agy install",
        "터미널에서 agy login": "Run agy login in a terminal",
        "https://x.ai/cli 의 설치 안내를 따르세요": "Follow the install guide at https://x.ai/cli",
        "터미널에서 grok login": "Run grok login in a terminal",
        "https://ollama.com/download 에서 설치": "Install from https://ollama.com/download",
        "터미널에서 ollama serve 또는 Ollama 앱 실행": "Run ollama serve in a terminal, or open the Ollama app",
        "터미널에서 gemini 를 실행해 로그인": "Run gemini in a terminal and log in",
        "터미널에서 codex login": "Run codex login in a terminal",
        "Codex는 대화만 권한에서도 파일을 읽을 수 있어, 제한을 확인할 때까지 막아 두었습니다": "Codex can read files even with the Talk permission, so it is blocked until its limits are verified",
        // AgentCatalog.swift: 모델 이름
        "Fable 최신": "Fable latest",
        "Opus 최신": "Opus latest",
        "Sonnet 최신": "Sonnet latest",
        "Haiku 최신": "Haiku latest",
        // AgentCatalog.swift: 실행 권한을 주기 전에 보여 주는 안전 안내. 단서를 빼거나 누그러뜨리지 않는다.
        "Claude의 명령은 샌드박스 안에서 돕니다. 작업 폴더 밖에는 쓰지 못하고, 폴더 안의 가려 둔 파일(.env 등)은 읽지 못하며, 명령의 네트워크 접속은 막혀 있습니다. 그래서 패키지 설치나 외부 API 호출이 필요한 명령은 실패합니다. 다만 폴더 밖의 파일을 명령으로 읽는 것은 막지 못합니다 (~/.ssh 같은 몇 곳만 가립니다). 폴더 안의 코드는 고칠 수 있으니, 실제로 돌아가는 서비스의 폴더라면 사본에서 하는 편이 안전합니다.": "Claude's commands run inside a sandbox. They cannot write outside the work folder, cannot read hidden files (.env and the like) in it, and have no network access. So commands that need to install packages or call an outside API will fail. Commands are not stopped from reading files outside the folder, though (only a few places such as ~/.ssh are hidden). They can also change the code inside the folder, so if this is the folder of a service that is actually running, it is safer to work on a copy.",
        "Antigravity의 명령은 샌드박스 안에서 돕니다. 작업 폴더와 임시 폴더 밖에는 쓰지 못하고, 명령의 네트워크 접속은 막혀 있으며, 지금 폴더에 있는 가린 파일(.env 등)은 읽지 못합니다. 다만 폴더 밖의 파일을 명령으로 읽는 것은 막지 못합니다 (~/.ssh 같은 몇 곳만 가립니다). 폴더 안의 코드는 고칠 수 있으니, 실제로 돌아가는 서비스의 폴더라면 사본에서 하는 편이 안전합니다.": "Antigravity's commands run inside a sandbox. They cannot write outside the work folder and the temporary folder, have no network access, and cannot read the hidden files (.env and the like) that are in the folder right now. Commands are not stopped from reading files outside the folder, though (only a few places such as ~/.ssh are hidden). They can change the code inside the folder, so if this is the folder of a service that is actually running, it is safer to work on a copy.",
        "Grok은 이 맥에서 아직 실행으로 확인하지 못했습니다. 문서대로라면 명령이 작업 폴더 샌드박스 안에서 돌지만, 가려 둔 파일을 명령으로 읽는 것까지 막히는지는 확인되지 않았습니다. 키가 든 폴더에서는 쓰지 않는 편이 안전합니다.": "Grok has not yet been checked by running it on this Mac. According to its documentation, commands run inside a sandbox limited to the work folder, but it has not been confirmed that reading hidden files with a command is blocked as well. It is safer not to use it in a folder that holds keys.",
        // AgentDetector.swift: 에이전트 상태
        "사용 가능": "Ready",
        "로그인 필요": "Login needed",
        "서버 꺼짐": "Server down",
        "미설치": "Not installed",
        "사용 막음": "Blocked",
        // AgentAdapter.swift
        "실행 파일을 찾지 못했습니다": "Could not find the executable",
        // AntigravityAdapter.swift, ClaudeAdapter.swift: 진행 표시. 뒤에 ": 파일 이름"이나 ": 명령"이 붙기도 한다.
        "파일 읽는 중": "Reading file",
        "파일 찾는 중": "Finding files",
        "파일 수정 중": "Editing file",
        "명령 실행 중": "Running command",
        "웹 찾는 중": "Browsing the web",
        "웹 검색 중": "Searching the web",
        "웹 페이지 읽는 중": "Reading web page",
        "하위 작업 중": "Running a subtask",
        "작업 중": "Working",
        "%@ 사용 중": "Using %@",
        // AntigravityAdapter.swift: 첫 차례 글 앞에 붙이는 표지와 오류
        "[파일 도구는 막혀 있다. 파일은 셸 명령으로 읽고 고친다]": "[The file tools are blocked. Read and change files with shell commands]",
        "작업 폴더가 너무 커서 가릴 파일을 모두 확인하지 못했습니다. 더 작은 폴더를 고르거나 권한을 대화만으로 낮춰 주세요.": "The work folder is too large to check for every file that should stay hidden. Pick a smaller folder or lower the permission to Talk.",
        "[토론 규칙: 이 대화가 끝날 때까지 지킨다]": "[Debate rules: follow them until this conversation ends]",
        "허락되지 않은 작업(%@)을 하려다 거부되어 답 없이 끝났습니다. 권한 단계를 올리거나, 작업 폴더 안에서만 일하도록 다시 시켜 주세요.": "It tried an action that is not allowed (%@), was refused, and ended without an answer. Raise the permission level, or ask it again to work only inside the work folder.",
        "보낼 글이 비어 있습니다": "There is no text to send",
        "Antigravity가 오류로 끝났습니다": "Antigravity ended with an error",
        // ClaudeAdapter.swift
        "Claude가 오류로 끝났습니다": "Claude ended with an error",
        // GrokAdapter.swift
        "Grok 오류": "Grok error",
        "생각 중": "Thinking",
        // OllamaAdapter.swift
        "Ollama 모델이 정해지지 않았습니다": "No Ollama model is selected",
        "Ollama 주소가 잘못됐습니다": "The Ollama address is not valid",
        "Ollama 서버가 %lld로 응답했습니다": "The Ollama server answered with status %lld",
        // PlainCLIAdapter.swift: 프롬프트를 나누는 표지
        "[규칙]": "[Rules]",
        "[내 이전 발언]": "[My earlier statement]",
        "[받은 내용]": "[What I received]",
        "[지금까지의 대화]": "[Conversation so far]",
        "[이번 요청]": "[This request]",
        // SessionStore.swift: transcript.md 의 제목과 표지. 토론의 언어로 적는다.
        "토론 기록: %@": "Debate transcript: %@",
        "시작: %@": "Started: %@",
        "참가자: %@": "Participants: %@",
        "배경": "Background",
        "%lld라운드": "Round %lld",
        "동의": "Agree",
        "이견": "Objection",
        "합의안 제시": "Proposal",
        "합의안": "Proposal",
        "쟁점: %@": "Issues: %@",
        "사회자 중재": "Moderator guidance",
        "사회자 결정": "Moderator ruling",
        // AppSettings.swift: 테마 이름. "시스템 설정"은 English+Engine.swift 에 있다.
        "라이트": "Light",
        "다크": "Dark",
        // ProcessRunner.swift
        "프로세스가 코드 %lld로 끝났습니다": "The process ended with code %lld",
    ]
}
