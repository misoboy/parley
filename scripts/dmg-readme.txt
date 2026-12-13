Parley
https://github.com/misoboy/parley

INSTALL
1. Drag Parley into the Applications folder.
2. Open Parley from Applications.

FIRST OPEN
Parley is free software built by volunteers and is not signed with a paid
Apple developer certificate, so macOS blocks it the first time.

  1. Open Parley once. macOS says it cannot be opened. Click Done.
  2. Open System Settings, go to Privacy & Security, scroll down
     and click "Open Anyway" next to the Parley message.
  3. Confirm with your password or Touch ID. You only do this once.

Or, also if macOS says the app is damaged, run this in Terminal and
then open Parley normally:

  xattr -dr com.apple.quarantine /Applications/Parley.app

Parley needs at least one AI agent command-line tool (Claude, Antigravity,
Ollama and others) installed and logged in on this Mac.


설치
1. Parley 를 Applications(응용 프로그램) 폴더로 끌어다 놓습니다.
2. 응용 프로그램에서 Parley 를 엽니다.

처음 열 때
Parley 는 자원봉사로 만드는 자유 소프트웨어이고 유료 애플 개발자 인증서로
서명하지 않았습니다. 그래서 macOS 가 처음 한 번은 실행을 막습니다.

  1. Parley 를 한 번 엽니다. 열 수 없다는 창이 뜨면 "완료"를 누릅니다.
  2. 시스템 설정의 "개인정보 보호 및 보안"으로 가서 아래로 내린 뒤
     Parley 안내 옆의 "확인 없이 열기"를 누릅니다.
  3. 암호나 Touch ID 로 확인합니다. 한 번만 하면 됩니다.

또는, 앱이 손상되었다고 나올 때에도, 터미널에서 아래 명령을 실행한 뒤
평소처럼 엽니다.

  xattr -dr com.apple.quarantine /Applications/Parley.app

이 맥에 AI 에이전트 명령줄 도구(Claude, Antigravity, Ollama 등)가 하나 이상
설치되고 로그인되어 있어야 합니다.
