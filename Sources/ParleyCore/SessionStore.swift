import Foundation

public struct SessionSummary: Identifiable, Sendable, Equatable {
    public let folderName: String
    public let sessionID: UUID
    public let topic: String
    public let createdAt: Date
    public let phase: SessionPhase
    public var id: String { folderName }
}

/// 세션을 폴더 하나로 저장한다: session.json, transcript.md, result.md.
/// 기본 위치는 ~/Parley 이다. (~/Documents 는 앱을 다시 빌드할 때마다 접근 허용 창이 떠서 피했다.)
public struct SessionStore: Sendable {
    public var root: URL

    /// 기본 저장 위치. 개발과 화면 캡처 때는 `PARLEY_HOME`으로 바꿔 실제 토론 기록을 건드리지 않는다.
    public static var defaultRoot: URL {
        if let custom = ProcessInfo.processInfo.environment["PARLEY_HOME"], !custom.isEmpty {
            return URL(fileURLWithPath: (custom as NSString).expandingTildeInPath, isDirectory: true)
        }
        return URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Parley", isDirectory: true)
    }

    public init(root: URL = SessionStore.defaultRoot) {
        self.root = root
    }

    public func folderURL(_ folderName: String) -> URL {
        root.appendingPathComponent(folderName, isDirectory: true)
    }

    /// 세션에 저장 폴더 이름이 없으면 날짜와 주제로 정한다.
    public func assignFolder(to session: inout Session) {
        guard session.folderName == nil else { return }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        let base = formatter.string(from: session.createdAt) + "-" + Self.slug(session.topic)
        var name = base
        var counter = 2
        while FileManager.default.fileExists(atPath: folderURL(name).path) {
            name = "\(base)-\(counter)"
            counter += 1
        }
        session.folderName = name
    }

    static func slug(_ text: String) -> String {
        let allowed = CharacterSet.alphanumerics
        var result = ""
        for scalar in text.unicodeScalars {
            if allowed.contains(scalar) {
                result.unicodeScalars.append(scalar)
            } else if !result.hasSuffix("-") {
                result += "-"
            }
            if result.count >= 30 { break }
        }
        let trimmed = result.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return trimmed.isEmpty ? "session" : trimmed
    }

    public static let resultFileName = "result.md"

    /// 저장된 결과물 파일. 예전 토론은 goal.md 로 남아 있다.
    public func resultURL(_ folderName: String) -> URL {
        let folder = folderURL(folderName)
        let current = folder.appendingPathComponent(Self.resultFileName)
        let legacy = folder.appendingPathComponent("goal.md")
        if !FileManager.default.fileExists(atPath: current.path), FileManager.default.fileExists(atPath: legacy.path) {
            return legacy
        }
        return current
    }

    public func save(_ session: Session) {
        guard let folderName = session.folderName else { return }
        let folder = folderURL(folderName)
        // 토론에는 작업 폴더의 내용이 담길 수 있어 다른 사용자 계정이 읽지 못하게 한다.
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        Self.makePrivate(folder)
        makeDefaultRootPrivate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(session) {
            try? data.write(to: folder.appendingPathComponent("session.json"), options: .atomic)
        }
        try? Self.transcriptMarkdown(session).write(to: folder.appendingPathComponent("transcript.md"),
                                                    atomically: true, encoding: .utf8)
        if session.phase == .done, let document = session.goalDocument {
            try? document.write(to: folder.appendingPathComponent(Self.resultFileName), atomically: true, encoding: .utf8)
        }
    }

    private static func makePrivate(_ folder: URL) {
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    }

    /// 앱이 만든 기본 폴더만 잠근다. 사용자가 고른 다른 위치의 권한은 건드리지 않는다.
    public func makeDefaultRootPrivate() {
        let standard = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Parley", isDirectory: true)
        guard root.standardizedFileURL.path == standard.standardizedFileURL.path,
              FileManager.default.fileExists(atPath: root.path) else { return }
        Self.makePrivate(root)
    }

    public func load(_ folderName: String) -> Session? {
        let url = folderURL(folderName).appendingPathComponent("session.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: url),
              var session = try? decoder.decode(Session.self, from: data) else { return nil }
        // 앱이 도중에 꺼졌던 세션은 멈춘 상태로 연다.
        if session.phase == .running { session.phase = .paused }
        for index in session.messages.indices where session.messages[index].isStreaming {
            session.messages[index].isStreaming = false
            session.messages[index].activity = nil
        }
        session.folderName = folderName
        return session
    }

    public func list() -> [SessionSummary] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return [] }
        return names.compactMap { name -> SessionSummary? in
            guard let session = load(name) else { return nil }
            return SessionSummary(folderName: name, sessionID: session.id, topic: session.topic,
                                  createdAt: session.createdAt, phase: session.phase)
        }.sorted { $0.createdAt > $1.createdAt }
    }

    public func delete(_ folderName: String) {
        try? FileManager.default.removeItem(at: folderURL(folderName))
    }

    public static func transcriptMarkdown(_ session: Session) -> String {
        // 기록은 토론의 것이므로 앱의 언어가 아니라 토론의 언어로 적는다.
        let lang = session.resolvedLanguage
        var lines = ["# " + String(format: L("토론 기록: %@", in: lang), session.topic), ""]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        lines.append("- " + String(format: L("시작: %@", in: lang), formatter.string(from: session.createdAt)))
        let people = session.participants.map { p in
            "\(p.name)" + (p.model.map { " (\($0))" } ?? "")
        }.joined(separator: ", ")
        lines.append("- " + String(format: L("참가자: %@", in: lang), people))
        if !session.background.isEmpty { lines += ["", "## " + L("배경", in: lang), session.background] }
        var round = -1
        for message in session.messages where message.kind != .document {
            if message.kind == .statement && message.round != round {
                round = message.round
                lines += ["", "## " + String(format: L("%lld라운드", in: lang), round)]
            }
            switch message.kind {
            case .statement:
                var label = ""
                switch message.verdict?.status {
                case .agree: label = " (" + L("동의", in: lang) + ")"
                case .object: label = " (" + L("이견", in: lang) + ")"
                case .propose: label = " (" + L("합의안 제시", in: lang) + ")"
                case nil: break
                }
                lines += ["", "### \(message.speakerName)\(label)", message.text]
                if let proposal = message.verdict?.proposal { lines += ["", "> " + L("합의안", in: lang), "", proposal] }
                if let issues = message.verdict?.openIssues, !issues.isEmpty {
                    lines += ["", String(format: L("쟁점: %@", in: lang), issues.joined(separator: " / "))]
                }
            case .moderation:
                lines += ["", "### " + L("사회자 중재", in: lang), message.text]
            case .ruling:
                lines += ["", "### " + L("사회자 결정", in: lang), message.text]
            case .system:
                lines += ["", "_\(message.text)_"]
            case .document:
                break
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
