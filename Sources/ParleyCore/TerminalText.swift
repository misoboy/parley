import Foundation

/// 에이전트의 글은 믿을 수 없는 입력이다. 터미널에 그대로 찍으면 제어 문자로 화면을 속이거나
/// 클립보드를 바꿀 수 있어, 줄바꿈과 탭만 남기고 제어 문자와 글 방향을 뒤집는 문자를 지운다.
public enum TerminalText {
    public static func sanitized(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars where isSafe(scalar) { result.append(scalar) }
        return String(result)
    }

    private static func isSafe(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x09, 0x0A: return true
        case 0x00...0x1F, 0x7F...0x9F: return false
        case 0x202A...0x202E, 0x2066...0x2069: return false
        default: return true
        }
    }
}
