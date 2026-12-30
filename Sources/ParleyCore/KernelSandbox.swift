import Foundation

/// 에이전트 CLI를 macOS 샌드박스로 감싸 가릴 파일을 커널에서 막는다.
/// CLI의 규칙은 적힌 경로와 글자를 비교해 `.ENV`처럼 대소문자만 바꾼 이름을 놓칠 수 있다.
/// 커널은 실제 파일로 비교하므로 이름 바꾸기나 링크로도 피할 수 없다.
/// 샌드박스 안에서 다시 샌드박스를 만들 수 없어, 스스로 명령을 가두는 실행 단계에는 쓰지 못한다.
enum KernelSandbox {
    static let launcher = "/usr/bin/sandbox-exec"

    static func profile(root: String, patterns: [String]) -> String {
        var names: [String] = []
        for pattern in patterns + WorkspaceScan.heavyFolders.sorted() {
            let trimmed = pattern.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            // 한글 이름은 풀어 쓴 꼴과 모아 쓴 꼴이 따로 저장될 수 있어 둘 다 넣는다.
            for form in [trimmed.precomposedStringWithCanonicalMapping, trimmed.decomposedStringWithCanonicalMapping] {
                let expression = regex(for: form)
                if !names.contains(expression) { names.append(expression) }
            }
        }
        var lines = ["(version 1)", "(allow default)"]
        for name in names {
            lines.append("(deny file-read* file-write* (require-all (subpath \"\(quoted(root))\") (regex #\"/\(name)(/.*)?$\")))")
        }
        return lines.joined(separator: "\n")
    }

    private static func quoted(_ path: String) -> String {
        path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    /// 파일 이름 글롭을 대소문자를 가리지 않는 정규식으로 바꾼다.
    static func regex(for glob: String) -> String {
        var result = ""
        var inBrackets = false
        for scalar in glob.unicodeScalars {
            // 대괄호 묶음은 아무 글자 하나로 넓혀 막는다. 덜 막는 것보다 더 막는 편이 안전하다.
            if inBrackets {
                if scalar == "]" { inBrackets = false }
                continue
            }
            let text = String(scalar)
            switch scalar {
            case "*": result += "[^/]*"
            case "?": result += "[^/]"
            case "[" where glob.contains("]"):
                inBrackets = true
                result += "[^/]"
            case "\"", "\\", "^", "[", "]": result += "[^/]"
            case ".", "(", ")", "{", "}", "+", "|", "$": result += "\\" + text
            default:
                let lower = text.lowercased(), upper = text.uppercased()
                result += scalar.isASCII && lower != upper ? "[\(lower)\(upper)]" : text
            }
        }
        return result
    }
}
