# Parley

[English](README.md)

[![CI](https://github.com/misoboy/parley/actions/workflows/ci.yml/badge.svg)](https://github.com/misoboy/parley/actions/workflows/ci.yml)
[![CodeQL](https://github.com/misoboy/parley/actions/workflows/codeql.yml/badge.svg)](https://github.com/misoboy/parley/actions/workflows/codeql.yml)
[![CodeFactor](https://www.codefactor.io/repository/github/misoboy/parley/badge)](https://www.codefactor.io/repository/github/misoboy/parley)
[![Engine coverage](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fmisoboy%2Fparley%2Fbadges%2Fcoverage.json)](https://github.com/misoboy/parley/actions/workflows/ci.yml)
[![License: GPL v3](https://img.shields.io/badge/license-GPL--3.0-blue.svg)](LICENSE)
![Platform: macOS 14+](https://img.shields.io/badge/platform-macOS%2014%2B-lightgrey.svg)
![Swift 6](https://img.shields.io/badge/Swift-6-orange.svg)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.ko.md)

이 맥에 설치된 AI 에이전트들이 주제를 놓고 토론해 완성도 높은 결과물과 방안을 만들어 내는 맥 앱입니다. 에이전트들은 서로의 안을 검증하고 고쳐 하나로 모으고, 사용자는 사회자로서 막힐 때 중재하거나 직접 결정합니다.

![두 에이전트가 토론해 결과물에 합의하는 Parley 화면](docs/images/demo-ko.gif)

*Claude와 Antigravity의 실제 토론을 빠르게 돌린 화면입니다.*

> **상태: 초기 실험 단계.** 지금까지 한 대의 맥에서만 만들고 써 봤습니다. 거친 부분이 있고, 에이전트에게 편집이나 실행 권한을 주기 전에 [안전](#안전)을 꼭 읽어 주세요.

## 왜 만들었나

모델 하나의 답은 초안입니다. Parley는 둘 이상의 에이전트에게 같은 질문을 주고 서로의 결과를 검토하게 한 뒤, 모두가 같은 글에 동의하거나 사용자가 결정할 때 멈춥니다. 결과는 바로 쓸 수 있는 문서입니다. 결론, 방안이나 결과물 그 자체, 근거, 위험, 남은 이견이 들어갑니다.

Parley는 이미 설치하고 로그인해 둔 에이전트 명령줄 도구를 실행합니다. 따로 계정이나 API 키를 받지 않습니다.

## 필요한 것

- macOS 14 이상 (애플 실리콘과 인텔 맥 모두)
- 지원하는 에이전트 CLI 하나 이상 (설치와 로그인 완료)

## 내려받기

[최신 릴리스](https://github.com/misoboy/parley/releases/latest)에서 `Parley-x.y.z.dmg`를 받아 열고, Parley를 응용 프로그램 폴더로 끌어다 놓습니다.

### 처음 열 때

Parley는 유료 애플 개발자 인증서로 서명하지 않았습니다. 그래서 macOS가 처음 한 번은 실행을 막습니다. 한 번만 허용하면 됩니다.

1. Parley를 엽니다. 열 수 없다는 창이 뜨면 **완료**를 누릅니다.
2. **시스템 설정**의 **개인정보 보호 및 보안**으로 가서 아래로 내린 뒤 Parley 안내 옆의 **확인 없이 열기**를 누릅니다.
3. 암호나 Touch ID로 확인합니다.

또는 터미널에서 아래 명령을 실행한 뒤 평소처럼 엽니다. 앱이 손상되었다고 나올 때에도 이 명령을 씁니다.

```sh
xattr -dr com.apple.quarantine /Applications/Parley.app
```

릴리스마다 DMG 옆에 `.sha256` 파일이 있습니다. `shasum -a 256 -c Parley-x.y.z.dmg.sha256`으로 받은 파일을 확인할 수 있습니다. DMG는 누군가의 개인 컴퓨터가 아니라 [공개된 워크플로](.github/workflows/release.yml)가 태그의 소스로 만듭니다.

## 소스에서 빌드

Swift 6 도구가 필요합니다. Xcode 16 이상, 또는 Command Line Tools만 있어도 됩니다 (`xcode-select --install`). 1분쯤 걸립니다.

```sh
git clone https://github.com/misoboy/parley.git
cd parley
./scripts/bundle.sh        # build/Parley.app 생성
open build/Parley.app
```

직접 빌드한 앱은 처음 열 때의 허용 절차 없이 열립니다. 테스트는 `./scripts/test.sh`로 돌립니다.

### 명령줄 앞단

`ParleyCLI`는 SwiftUI 앱 없이 터미널에서 토론을 돌립니다. Swift 6 도구로 macOS와 리눅스에서 빌드되고 실행됩니다 (윈도우는 아직 시험하지 않았습니다).

```sh
swift build
swift run ParleyCLI --list-agents
swift run ParleyCLI --topic "어떤 데이터베이스를 쓸까?" --agent claude --agent ollama:gemma --rounds 4
```

`--agent <이름[:모델]>`은 여러 번 쓸 수 있고, `--rounds 0`은 제한 없음, `--folder`는 작업 폴더, `--home`은 토론 저장 위치, `--no-web`은 웹 사용 끄기, `--language ko|en`은 출력 언어를 바꿉니다. 토론 중에는 Enter로 계속하거나 `중재 <내용>`, `결정 <내용>`, `마무리`, `그만` (영어 명령도 가능)을 입력합니다.

## 토론 진행 방식

1. 주제를 적고 시작합니다. 쓸 수 있는 에이전트 하나가 올라와 있고 `+`로 더 넣습니다.
2. 1라운드는 서로의 답을 보지 않고 동시에 초안을 냅니다.
3. 2라운드부터 차례대로 서로의 안을 검증하고 고칩니다. 발언 끝에는 판정(`propose`, `agree`, `object`)이 붙습니다.
4. 전원이 같은 글에 동의하면 합의입니다.
5. 최대 라운드에 닿거나 같은 쟁점이 반복되면 사회자를 부릅니다. 중재, 결정, 계속, 마무리 중에서 고릅니다.
6. 서기를 맡은 에이전트가 최종 문서를 쓰고 나머지가 한 번 확인한 뒤, 사용자가 승인하거나 수정을 요청합니다.

언제든 일시정지, 정지, 이어서 진행, 끼어들기를 할 수 있습니다. 에이전트가 하나면 토론 대신 사용자와 결과물을 다듬습니다. 카드에는 에이전트별 누적 토큰이 보입니다.

최종 문서의 본문은 사회자가 읽기 쉽게 쉬운 말로 씁니다. 파일 이름이나 코드 이름 같은 구현 세부는 맨 끝의 "기술 세부"에 모읍니다.

## 지원하는 에이전트

| 에이전트 | 상태 | 고를 수 있는 권한 |
|---|---|---|
| Claude (`claude`) | 검증 완료 | 대화만, 읽기, 편집, 실행 |
| Antigravity (`agy`) | 검증 완료 | 대화만, 읽기, 편집, 실행 |
| Ollama | 검증 완료 | 대화만 |
| Grok (`grok`) | 문서 기준 작성, 미검증 | 대화만, 읽기, 편집, 실행 |
| Gemini (`gemini`) | 미검증 | 대화만 |
| Codex (`codex`) | 제한을 검증할 때까지 막음 | 없음 |

"검증 완료"는 실제 CLI로 어댑터를 돌리고 권한 제한까지 시험했다는 뜻입니다. 설치 여부, 로그인, 버전, 모델은 자동으로 감지합니다. 지금 가장 도움이 되는 기여는 미검증 에이전트를 검증하는 일입니다. [에이전트 추가하기](docs/adding-an-agent.md)를 참고하세요.

## 권한

에이전트마다 권한 단계를 고릅니다.

| 단계 | 할 수 있는 일 |
|---|---|
| 대화만 | 도구 없음 |
| 읽기 (기본) | 웹 사용, 작업 폴더 읽기와 검색 |
| 편집 | 읽기에 더해 작업 폴더의 파일 수정 |
| 실행 | 편집에 더해 작업 폴더에서 명령 실행 |

편집이나 실행은 한 토론에 한 에이전트만 가집니다. 다른 에이전트에게 주면 이전 보유자는 읽기로 내려가고, 나머지는 그 에이전트가 한 일을 검토합니다.

### 웹 사용

읽기부터는 에이전트가 웹을 검색하고 페이지를 열 수 있습니다. 파일이나 웹 페이지에 숨은 지시에 속으면 읽은 내용을 웹 주소로 보낼 수 있으니, 민감한 작업 폴더라면 권한 메뉴에서 **웹 사용**을 끄세요. Antigravity의 검색 기능은 끌 수 없고, 페이지를 여는 것만 막힙니다.

### 작업 폴더

작업 폴더를 정하면 에이전트가 그 폴더의 코드와 문서를 읽고 근거를 대며 토론합니다.

- 읽기는 그 폴더 안으로 한정됩니다.
- 비밀 정보로 보이는 파일(`.env`, `*.pem`, `*.key`, `*secret*`, `*credential*` 등)은 읽기, 검색, 편집, 명령에서 가립니다. 목록은 설정에서 고칩니다.
- 폴더를 읽지 못하는 에이전트는 다른 참가자가 인용한 내용으로 판단합니다.

## 안전

Parley는 이 컴퓨터에서 에이전트 CLI를 실행하고, 허락하면 그중 하나가 파일을 고치고 명령을 실행합니다. 편집이나 실행을 쓰기 전에 읽어 주세요.

- **Claude 실행 단계**: 명령이 Claude Code 샌드박스 안에서 돕니다. 작업 폴더 밖 쓰기, 폴더 안의 가린 파일 읽기, 명령의 네트워크 접속이 막힙니다. 패키지 설치처럼 네트워크가 필요한 명령은 실패합니다. **폴더 밖 파일을 명령으로 읽는 것은 완전히 막지 못합니다.** `~/.ssh` 같은 잘 알려진 몇 곳만 가립니다.
- **Antigravity 실행 단계**: 명령이 터미널 샌드박스 안에서 돕니다. 작업 폴더와 임시 폴더 밖 쓰기, 네트워크 접속이 막히고 폴더 안의 가린 파일은 읽지 못합니다. **폴더 밖 파일을 명령으로 읽는 것은 완전히 막지 못합니다.** `~/.ssh` 같은 잘 알려진 몇 곳만 가립니다.
- **Grok**: 문서대로 만들었지만 실행해 보지 못했습니다. 키가 든 폴더에서는 쓰지 마세요.
- 샌드박스는 작업 폴더 안의 코드를 고치는 것까지 막지 않습니다. 실제로 돌아가는 서비스의 폴더라면 사본에서 하세요.
- 이 제한은 특정 CLI 버전(Claude Code 2.1.358, Antigravity 1.6.4)에서 시험했습니다. CLI가 업데이트되면 달라질 수 있습니다.

보안 문제 신고는 [SECURITY.md](SECURITY.md)를 봐 주세요.

## 언어

화면과 토론 모두 한국어와 영어를 지원합니다. 맥의 언어 설정을 따르고, 설정에서 고정할 수 있습니다. 토론은 시작할 때의 언어를 끝까지 유지합니다. 에이전트는 그 언어로 토론하고 최종 문서를 씁니다.

## 테마

기본은 다크입니다. 사이드바 위의 버튼이나 설정에서 라이트로 바꾸거나 맥의 화면 모드를 따르게 할 수 있습니다.

![라이트 테마의 Parley](docs/images/light-ko.png)

## 저장 위치

- 토론: `~/Parley/<날짜-주제>/` 아래 `result.md`, `transcript.md`, `session.json`
- 설정: `~/Library/Application Support/Parley/settings.json`

Parley가 직접 어디로 보내는 데이터는 없습니다. 에이전트는 평소처럼 각자의 서비스와 통신합니다.

## 알려진 한계

- SwiftUI 앱은 macOS 전용이며, 엔진과 `ParleyCLI`는 리눅스에서도 빌드됩니다. 윈도우는 계획 항목을 봐 주세요.
- 내려받는 앱은 애플 서명과 공증이 없어 처음 열 때 한 단계가 더 필요합니다. [처음 열 때](#처음-열-때)를 봐 주세요.
- 인텔용 빌드는 아직 로제타로만 실행해 봤고 인텔 맥에서는 확인하지 못했습니다.
- 큰 폴더에서 긴 토론을 하면 토큰을 많이 씁니다. 카드마다 토큰 수가 보입니다.

## 계획

- Grok, Gemini, Codex 어댑터 검증
- 더 많은 화면 언어 (한국어와 영어는 들어 있습니다)
- 목록에 없는 에이전트 직접 등록
- 편집 권한을 가진 에이전트의 변경 내용을 검토자에게 보여 주기
- 합의한 결과를 에이전트에게 맡겨 실행하기
- 서명과 공증을 거친 배포판

### 윈도우와 리눅스

앱은 지금 macOS만 지원합니다. 윈도우와 리눅스 지원은 장기 과제이고, 함께할 분을 찾습니다. 특히 그 환경에서 시험해 줄 수 있는 분의 도움이 필요합니다.

1. **엔진을 앱에서 분리합니다.** 토론 엔진(`ParleyCore`)과 `ParleyCLI`는 macOS와 리눅스에서 빌드되고 테스트를 통과합니다 (CI 검증). 윈도우 지원은 아직 열려 있습니다.
2. **그 엔진 위에 윈도우용 화면을 만듭니다.** 지금 화면은 SwiftUI라 그대로 쓸 수 없습니다. 어떤 기술로 만들지는 논의해서 정합니다.

시작하기 전에 알아 둘 점이 두 가지 있습니다. 엔진을 윈도우에서 빌드해 본 적은 아직 없어 옮기는 작업이 필요합니다. 그리고 실행 권한은 각 에이전트 CLI의 샌드박스에 기대는데 macOS 밖에서는 다르게 동작할 수 있습니다. 그래서 새 환경은 제한을 검증하기 전까지 대화만과 읽기만 엽니다.

## 기여

기여를 환영합니다. 한국어와 영어 모두 좋습니다. [CONTRIBUTING.ko.md](CONTRIBUTING.ko.md)부터 읽어 주세요. 코드 구조는 [docs/architecture.md](docs/architecture.md)에 있습니다.

## 라이선스

[GPL-3.0-or-later](LICENSE). Parley를 쓰고, 고치고, 나눌 수 있습니다. 고친 버전은 소스와 함께 같은 라이선스로 공개해야 합니다.

Parley는 [misoboy](https://github.com/misoboy)가 만들었고 이 저장소가 원본 프로젝트입니다. [NOTICE](NOTICE)의 추가 조건에 따라

- 모든 복사본과 수정본에 저작권 표시와 "Original project" 표시를 그대로 둡니다.
- 수정본은 수정본이라고 밝히고, Parley를 바탕으로 했다고 적고, 이 저장소를 링크합니다. 원본인 것처럼 내세우지 않습니다.
- 수정본은 다른 이름과 아이콘을 씁니다. "Parley"라는 이름과 아이콘은 그 용도로 허락하지 않습니다.
