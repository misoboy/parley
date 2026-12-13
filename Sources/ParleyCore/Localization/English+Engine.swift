/// Models.swift 와 DebateEngine.swift 의 문구.
extension EnglishTable {
    static let engine: KeyValuePairs<String, String> = [
        "시스템 설정": "System",
        // 권한
        "대화만": "Talk",
        "읽기": "Read",
        "편집": "Edit",
        "실행": "Run",
        "도구 없이 아는 것만으로 말합니다": "Answers from what it knows, with no tools",
        "웹을 검색하고 작업 폴더를 읽습니다": "Searches the web and reads the work folder",
        "읽기에 더해 작업 폴더의 파일을 고칩니다": "Read, plus changing files in the work folder",
        "편집에 더해 작업 폴더에서 명령을 실행합니다": "Edit, plus running commands in the work folder",
        // 사회자를 부르는 이유
        "정해 둔 라운드 안에 합의하지 못했어요": "No agreement within the round limit",
        "같은 쟁점이 반복되고 있어요": "The same issue keeps coming back",
        "합의안을 검토해 주세요": "Please review the proposal",
        "%@ 실행에 실패했어요": "%@ failed to run",
        // 토론 진행 알림
        "사회자": "Moderator",
        "새 참가자가 합류했습니다: %@": "A new participant joined: %@",
        "참가자가 토론에서 빠졌습니다: %@": "A participant left the debate: %@",
        "결과물을 작성합니다.": "Writing the result.",
        "사회자가 토론을 마무리했습니다. 결과물을 작성합니다.": "The moderator wrapped up the debate. Writing the result.",
        "결과물을 승인하고 저장했습니다.": "The result was approved and saved.",
        "사회자: %@": "Moderator: %@",
        "문서 수정 요청: %@": "Requested changes to the document: %@",
        "참가자 전원이 합의했습니다. 결과물을 작성합니다.": "Everyone agreed. Writing the result.",
        "빈 응답을 받았습니다": "The agent returned an empty answer",
        "(중단됨)": "(stopped)",
        "참가자를 찾지 못했습니다": "Participant not found",
    ]
}
