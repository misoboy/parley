import Testing
@testable import ParleyCore

@Suite struct TerminalTextTests {
    @Test func removesTerminalControlSequences() {
        // 화면 지우기, 클립보드 쓰기(OSC 52), C1 제어 문자, 줄 덮어쓰기
        #expect(TerminalText.sanitized("a\u{1B}[2Jb") == "a[2Jb")
        #expect(TerminalText.sanitized("\u{1B}]52;c;ZXZpbA==\u{07}x") == "]52;c;ZXZpbA==x")
        #expect(TerminalText.sanitized("a\u{9B}31mb") == "a31mb")
        #expect(TerminalText.sanitized("safe\rfake\u{08}") == "safefake")
        #expect(TerminalText.sanitized("a\u{202E}b\u{2066}c") == "abc")
    }

    @Test func keepsOrdinaryText() {
        let text = "가나다\n\t- item 👩‍💻 café"
        #expect(TerminalText.sanitized(text) == text)
        #expect(TerminalText.sanitized("a\r\nb") == "a\nb")
    }
}
