/// 앱 껍데기(Theme.swift, ParleyApp.swift, AppModel.swift)의 문구.
extension EnglishTable {
    static let shell: KeyValuePairs<String, String> = [
        // Theme.swift: 판정 표시. "동의", "이견", "합의안 제시"는 기록 파일과 같이 쓰므로 English+Core.swift 에 있다.
        // Theme.swift: 토큰 사용량. 숫자를 줄여 적는 법(천, 만과 k, M)은 formatTokens 가 언어별로 정한다.
        "%@ 토큰": "%@ tokens",
        "입력 %@ (그중 캐시에서 읽음 %@)": "Input %@ (%@ of that read from cache)",
        "출력 %@": "Output %@",
        "%lld번의 차례를 합친 값": "Turns added together: %lld",
        "정가 기준 약 $%.2f (구독이면 실제 청구액과 다릅니다)": "About $%.2f at list price (a subscription is billed differently)",
        // Theme.swift: 복사 버튼
        "복사됨": "Copied",
        "전체 내용을 복사합니다": "Copy the full text",
        // Theme.swift: 토론 진행 상태
        "준비": "Not started",
        "토론 중": "Debating",
        "일시정지": "Paused",
        "사회자 차례": "Your turn",
        "결과물 작성 중": "Writing the result",
        "승인 대기": "Awaiting approval",
        "완료": "Done",
        "중단됨": "Stopped",
        // ParleyApp.swift: 메뉴와 사이드바
        "새 토론": "New debate",
        "AI 토론으로 결과물 만들기": "Results from AI debate",
        "지난 토론": "Past debates",
        "끝낸 토론이 여기에 쌓입니다": "Finished debates appear here",
        "Finder에서 보기": "Show in Finder",
        "삭제": "Delete",
        // ParleyApp.swift: 테마 버튼
        "테마": "Theme",
        "테마: %@": "Theme: %@",
        // AppModel.swift: 작업 폴더 고르는 창
        "선택": "Choose",
        "에이전트가 읽고 토론할 작업 폴더를 고르세요": "Choose the work folder for the agents to read and debate",
    ]
}
