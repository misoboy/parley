import Foundation

/// 발언 끝의 판정 블록을 읽는다. 모델이 형식을 조금 틀려도 최대한 살린다.
public enum VerdictParser {
    /// 원문에서 판정 블록을 떼어 낸 본문과 판정을 돌려준다.
    public static func parse(_ raw: String) -> (display: String, verdict: Verdict?) {
        // 1) ```verdict ... ``` 블록 (마지막 것)
        if let match = lastMatch(in: raw, pattern: "```\\s*verdict\\s*\\n?([\\s\\S]*?)```"),
           let verdict = decode(match.body) {
            return (strip(raw, match.range), verdict)
        }
        // 2) status가 들어 있는 ```json ... ``` 블록
        if let match = lastMatch(in: raw, pattern: "```\\s*(?:json)?\\s*\\n?(\\{[\\s\\S]*?\\})\\s*```"),
           match.body.contains("\"status\""), let verdict = decode(match.body) {
            return (strip(raw, match.range), verdict)
        }
        // 3) 닫히지 않은 verdict 블록이나 글 끝의 맨 JSON
        if let match = lastMatch(in: raw, pattern: "(?:```\\s*verdict\\s*\\n?)?(\\{[^{}]*\"status\"[\\s\\S]*\\})\\s*(?:```)?\\s*$"),
           let verdict = decode(match.body) {
            return (strip(raw, match.range), verdict)
        }
        return (raw.trimmingCharacters(in: .whitespacesAndNewlines), nil)
    }

    /// 스트리밍 중에는 판정 블록이 시작되는 곳부터 화면에서 감춘다.
    public static func streamingDisplay(_ raw: String) -> String {
        if let range = raw.range(of: "```verdict") ?? raw.range(of: "``` verdict") {
            return String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return raw
    }

    // MARK: 내부

    private static func lastMatch(in text: String, pattern: String) -> (range: Range<String.Index>, body: String)? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let match = regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).last,
              match.numberOfRanges >= 2,
              let whole = Range(match.range, in: text),
              let body = Range(match.range(at: 1), in: text) else { return nil }
        return (whole, String(text[body]))
    }

    private static func strip(_ raw: String, _ range: Range<String.Index>) -> String {
        var text = raw
        text.removeSubrange(range)
        // 블록이 글 중간에 있었으면 빈 줄이 겹치므로 하나로 줄인다.
        while text.contains("\n\n\n") { text = text.replacingOccurrences(of: "\n\n\n", with: "\n\n") }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func decode(_ body: String) -> Verdict? {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if let data = trimmed.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let statusText = object["status"] as? String, let status = status(from: statusText) {
            let proposal = (object["proposal"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let issuesAny = object["open_issues"] ?? object["openIssues"] ?? object["issues"]
            var issues: [String] = []
            if let list = issuesAny as? [Any] {
                issues = list.compactMap { $0 as? String }
            } else if let single = issuesAny as? String, !single.isEmpty {
                issues = [single]
            }
            return Verdict(status: status, proposal: (proposal?.isEmpty ?? true) ? nil : proposal,
                           openIssues: clean(issues))
        }
        return decodeLoosely(trimmed)
    }

    /// JSON이 깨졌을 때(문자열 안의 줄바꿈 등) 필드를 하나씩 찾아 읽는다.
    private static func decodeLoosely(_ body: String) -> Verdict? {
        guard let statusText = firstGroup(in: body, pattern: "\"status\"\\s*:\\s*\"([^\"]+)\""),
              let status = status(from: statusText) else { return nil }
        var proposal = firstGroup(in: body, pattern: "\"proposal\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\"")
        proposal = proposal.map(unescape)?.trimmingCharacters(in: .whitespacesAndNewlines)
        var issues: [String] = []
        if let list = firstGroup(in: body, pattern: "\"(?:open_issues|openIssues|issues)\"\\s*:\\s*\\[([\\s\\S]*?)\\]"),
           let regex = try? NSRegularExpression(pattern: "\"((?:[^\"\\\\]|\\\\.)*)\"") {
            let ns = list as NSString
            issues = regex.matches(in: list, range: NSRange(location: 0, length: ns.length))
                .map { unescape(ns.substring(with: $0.range(at: 1))) }
        }
        return Verdict(status: status, proposal: (proposal?.isEmpty ?? true) ? nil : proposal,
                       openIssues: clean(issues))
    }

    private static func firstGroup(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges >= 2 else { return nil }
        return ns.substring(with: match.range(at: 1))
    }

    private static func unescape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\t", with: "\t")
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }

    private static func clean(_ issues: [String]) -> [String] {
        issues.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    static func status(from text: String) -> Verdict.Status? {
        let lower = text.lowercased().trimmingCharacters(in: .whitespaces)
        // 아래 한국어 낱말은 화면 문구가 아니라 에이전트의 답에서 찾는 값이다. 번역하지 않는다.
        if lower.contains("disagree") || lower.contains("object") || lower.contains("반대") || lower.contains("이견") { // l10n:ignore
            return .object
        }
        if lower.contains("agree") || lower.contains("동의") { return .agree } // l10n:ignore
        if lower.contains("propos") || lower.contains("제안") { return .propose } // l10n:ignore
        return nil
    }
}
