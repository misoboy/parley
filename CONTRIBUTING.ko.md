# Parley에 기여하기

[English](CONTRIBUTING.md)

관심 가져 주셔서 고맙습니다. Parley는 이제 막 시작한 프로젝트라 작은 수정, 버그 신고, "이 에이전트로 해 봤더니 이렇게 됐다"는 기록 모두 도움이 됩니다. 이슈와 풀 리퀘스트는 한국어와 영어 모두 좋습니다.

## 도울 수 있는 일

- **에이전트 검증.** Grok, Gemini, Codex 어댑터는 실제 CLI로 돌려 보지 못했습니다. 설치해 둔 것이 있다면 써 보고 되는 것과 안 되는 것을 알려 주세요. [docs/adding-an-agent.md](docs/adding-an-agent.md)를 참고하세요.
- **호환성 깨짐 신고.** 에이전트 CLI는 옵션과 출력 형식이 자주 바뀝니다. 업데이트 뒤 Parley가 안 되면 "Agent compatibility" 이슈로 CLI 버전과 함께 알려 주세요.
- **언어 추가와 번역 개선.** 한국어와 영어가 들어 있습니다. 영어 번역은 `Sources/ParleyCore/Localization/`에 있습니다.
- **버그 수정과 화면 개선.** `good first issue` 표시가 붙은 이슈는 작고 독립적입니다.
- **토론 방식 개선.** 에이전트가 따르는 규칙은 `Sources/ParleyCore/Prompts.swift`에 있습니다.

큰 작업은 시작하기 전에 이슈를 먼저 열어 방향을 맞춰 주세요.

## 준비

macOS 14 이상과 Swift 6 도구가 필요합니다. Xcode는 없어도 되고 Command Line Tools면 충분합니다.

```sh
git clone https://github.com/misoboy/parley.git
cd parley
./scripts/test.sh            # 테스트
./scripts/bundle.sh debug    # build/Parley.app 생성
open build/Parley.app
```

`swift test` 대신 `./scripts/test.sh`를 쓰세요. Xcode가 없으면 테스트 매크로에 플러그인 경로가 필요한데 스크립트가 대신 넣어 줍니다.

## 폴더 구성

| 경로 | 내용 |
|---|---|
| `Sources/ParleyCore` | 모델, 에이전트 감지, 어댑터, 토론 엔진, 프롬프트, 저장. 화면 코드는 없습니다. |
| `Sources/Parley` | SwiftUI 앱. 색, 아바타, 카드, 버튼 모양은 `Theme.swift`에 모았습니다. |
| `Tests/ParleyCoreTests` | 가짜 에이전트로 엔진을 검증하는 테스트와 파서, 감지기 테스트. |
| `scripts/` | `bundle.sh`는 앱 빌드, `test.sh`는 테스트, `make-icon.swift`는 아이콘 생성. |
| `docs/` | 구조 설명과 에이전트 추가 안내. |

자세한 내용은 [docs/architecture.md](docs/architecture.md)에 있습니다.

## 내 토론 기록을 건드리지 않고 개발하기

환경변수로 토론을 바로 시작하고, 창을 이미지로 받고, 시험 데이터를 따로 둘 수 있습니다. 값을 줬을 때만 동작합니다.

```sh
PARLEY_HOME=/tmp/parley-dev \
PARLEY_AUTOSTART="주제" \
PARLEY_AGENTS="claude:haiku,ollama" \
PARLEY_MAX_ROUNDS=2 \
PARLEY_SNAPSHOT=/tmp/shot \
  build/Parley.app/Contents/MacOS/Parley
```

- `PARLEY_HOME`은 토론 저장 위치를 `~/Parley`가 아닌 곳으로 바꿉니다.
- `PARLEY_SNAPSHOT`은 2초마다 창을 PNG로 저장합니다. 화면 녹화 권한 없이 화면을 확인할 수 있습니다.
- `./scripts/record-demo.sh`는 실제 토론을 녹화해 README의 움직이는 화면을 다시 만듭니다 (`ffmpeg` 필요).
- 전체 목록은 `Sources/Parley/DebugHooks.swift` 맨 위에 있습니다.

## 변경 절차

1. 저장소를 포크하고 `main`에서 브랜치를 만듭니다.
2. 한 가지 주제에 집중합니다. 주제 하나에 풀 리퀘스트 하나.
3. 엔진, 파서, 어댑터를 고치면 테스트를 추가하거나 고칩니다. CLI 출력을 이벤트로 바꾸는 코드와 권한 단계를 CLI 옵션으로 바꾸는 코드에는 테스트가 있어야 합니다.
4. `./scripts/test.sh`와 `python3 scripts/check-l10n.py`를 돌립니다. 둘 다 통과해야 합니다. 테스트가 어느 줄까지 닿는지 보려면 `./scripts/test.sh --enable-code-coverage`를 돌린 뒤 `python3 scripts/coverage.py "$(swift test --show-codecov-path)"`를 실행합니다.
5. 화면을 바꿨다면 전과 후 화면을 붙입니다.
6. 풀 리퀘스트를 열고 양식을 채웁니다.

### 코드 스타일

- 주변 코드를 따릅니다. 포매터는 설정돼 있지 않습니다.
- `@State` 대신 `@ViewState`를 씁니다. `@State` 매크로 플러그인은 Xcode에만 있고, Parley는 Command Line Tools만으로 빌드돼야 합니다 (`Sources/Parley/ViewState.swift`).
- 주석은 무엇이 아니라 왜를 설명합니다. 기존 주석은 한국어이고 새 주석은 한국어와 영어 모두 됩니다.
- 외부 의존성은 논의 없이 추가하지 않습니다. 지금은 하나도 없습니다.

### 화면 문구

- 원문은 한국어입니다. 문구는 `L("한국어")`로 쓰고, 영어는 `Sources/ParleyCore/Localization/English+*.swift`의 표에 추가합니다. 두 언어 모두 개발자가 아닌 사람도 이해하는 쉬운 말로 씁니다.
- 값이 들어가면 `L("%@ 모델", name)`처럼 씁니다. 글은 `%@`, 정수는 `%lld`입니다. 키 안에 Swift 보간을 넣지 않습니다.
- `python3 scripts/check-l10n.py`가 감싸지 않은 문구와 영어가 없는 문구를 찾아 줍니다. CI에서도 돕니다.
- 에이전트에게 보내는 글(`Prompts.swift`)은 한국어와 영어를 나란히 둡니다. 둘을 함께 고칩니다.
- 가운뎃점(`·`)으로 단어를 잇지 않습니다. 쉼표나 "와/과"를 씁니다.

### 권한과 샌드박스에 닿는 변경

Parley의 약속은 에이전트가 사용자가 고른 단계 이상은 하지 못한다는 것입니다. 에이전트 CLI에 넘기는 옵션이나 설정을 바꾼다면

- 실제 CLI로 어떻게 시험했는지와 CLI 버전을 풀 리퀘스트에 적습니다.
- 막혀야 하는 경우를 시험합니다. 가린 파일 읽기, 작업 폴더 밖 쓰기, 명령의 네트워크 접속.
- 진짜 키로 시험하지 않습니다. 가짜 키를 넣은 임시 폴더를 씁니다.
- 제한을 확인하지 못했다면 그 에이전트의 `verified`는 `false`로, `maxPermission`은 낮게 둡니다.

## 커밋 메시지

짧고 구체적으로 씁니다. 예: "Add Codex adapter", "무제한일 때 라운드 표시 수정". 관련 이슈가 있으면 번호를 적습니다.

## 버그 신고

버그 신고 양식을 써 주세요. macOS 버전, 에이전트 CLI와 버전, 권한 단계, 기대한 동작이 가장 도움이 됩니다. 로그와 토론 기록을 붙일 때는 개인 정보를 지워 주세요.

## 보안 문제

보안 문제는 공개 이슈로 올리지 마세요. [SECURITY.md](SECURITY.md)를 봐 주세요.

## 행동 규범

참여하면 [행동 규범](CODE_OF_CONDUCT.md)을 따르는 데 동의하는 것입니다.

## 라이선스

기여한 내용은 프로젝트와 같은 [GPL-3.0-or-later](LICENSE)와 [NOTICE](NOTICE)의 추가 조건을 따릅니다. 기여한 부분의 저작권은 기여자에게 있습니다.
