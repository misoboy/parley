import Foundation
import Testing
@testable import ParleyCore

/// 언어 전환. 전역 언어는 바꾸지 않고 언어를 직접 넘겨서 확인한다 (다른 테스트는 한국어 기본값에 기댄다).
struct LocalizationTests {
    @Test func 기본은_한국어이고_영어는_표에서_찾는다() {
        #expect(Localizer.language == .korean)
        #expect(L("읽기") == "읽기")
        #expect(L("읽기", in: .english) == "Read")
        // 번역이 없는 글은 원문을 그대로 돌려준다.
        #expect(L("표에 없는 글", in: .english) == "표에 없는 글")
    }

    @Test func 시스템_설정은_맥의_선호_언어를_따른다() {
        #expect(Localizer.resolve(.system, preferred: ["ko-KR", "en-US"]) == .korean)
        #expect(Localizer.resolve(.system, preferred: ["en-US", "ko-KR"]) == .english)
        #expect(Localizer.resolve(.system, preferred: ["ja-JP"]) == .english)
        #expect(Localizer.resolve(.system, preferred: []) == .english)
        #expect(Localizer.resolve(.english, preferred: ["ko-KR"]) == .english)
        #expect(Localizer.resolve(.korean, preferred: ["en-US"]) == .korean)
    }

    /// 값이 들어가는 문구는 한국어와 영어의 자리 표시가 같아야 한다. 다르면 실행 중에 깨진 글이 나오거나 죽는다.
    @Test func 번역의_자리_표시는_원문과_같다() throws {
        let pattern = try NSRegularExpression(pattern: #"%(?:\d+\$)?(?:0?\d*)(@|lld|ld|d|%)"#)
        func specifiers(_ text: String) -> [String] {
            let range = NSRange(text.startIndex..., in: text)
            return pattern.matches(in: text, range: range).compactMap { match in
                Range(match.range(at: 1), in: text).map { String(text[$0]) }
            }.filter { $0 != "%" }.sorted()
        }
        #expect(!EnglishTable.all.isEmpty)
        for (korean, english) in EnglishTable.all {
            #expect(specifiers(korean) == specifiers(english), "자리 표시가 다르다: \(korean) → \(english)")
            #expect(!english.isEmpty, "빈 번역: \(korean)")
        }
    }

    @Test func 번역에_가운뎃점과_긴_줄표를_쓰지_않는다() {
        for (korean, english) in EnglishTable.all {
            #expect(!english.contains("·") && !english.contains("—"), "쓰지 않는 기호: \(korean) → \(english)")
        }
    }

    @Test func 예전_토론_기록은_한국어로_읽는다() throws {
        var session = Session(topic: "주제")
        session.language = nil
        let restored = try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(session))
        #expect(restored.resolvedLanguage == .korean)

        session.language = .english
        let english = try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(session))
        #expect(english.resolvedLanguage == .english)
    }

    @Test func 영어_토론에는_영어_규칙과_문서_틀을_보낸다() {
        let participant = Participant(kind: .claude, name: "Claude")
        let rules = Prompts.rules(for: participant, hasWorkspace: true, language: .english)
        #expect(rules.contains("Write in English."))
        #expect(rules.contains("```verdict"))
        #expect(rules.contains(#""status": "propose""#))
        #expect(!rules.contains("한국어"))

        var session = Session(topic: "How should a 12-person book club run next spring?")
        session.language = .english
        let opening = Prompts.opening(session, solo: false)
        #expect(opening.hasPrefix("[Topic]\nHow should"))

        let document = Prompts.finalDocument(session)
        #expect(document.contains("## Conclusion"))
        #expect(document.contains("## Technical details"))
        #expect(document.contains("[Writing principles]"))
        #expect(!document.contains("## 결론"))
    }

    @Test func 한국어_토론의_규칙은_그대로다() {
        let participant = Participant(kind: .claude, name: "Claude")
        let rules = Prompts.rules(for: participant, language: .korean)
        #expect(rules.contains("한국어로 말한다."))
        #expect(rules.contains("```verdict"))
        var session = Session(topic: "주제")
        session.language = .korean
        #expect(Prompts.finalDocument(session).contains("## 결론"))
    }
}
