import Foundation
import ParleyCore
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(ucrt)
import ucrt
#endif

/// 터미널에서 토론 한 판을 돌리는 최소한의 앞단. 화면 없이 엔진만 쓴다.
@main
struct ParleyCLI {
    @MainActor
    static func main() async {
        #if canImport(Glibc)
        // 리눅스용 Foundation이 프로세스를 띄울 때 버퍼 끝을 넘겨 읽어 죽는 버그가 있다 (6.4.4까지).
        // 메모리 아레나를 하나로 두면 피할 수 있다. -8은 glibc의 M_ARENA_MAX다.
        // Swift의 Glibc 모듈에 mallopt가 없어 이름으로 찾아 부른다.
        if let symbol = dlsym(nil, "mallopt") {
            typealias Mallopt = @convention(c) (CInt, CInt) -> CInt
            _ = unsafeBitCast(symbol, to: Mallopt.self)(-8, 1)
        }
        #endif

        let settings = AppSettings.load()
        Localizer.language = Localizer.resolve(settings.language)

        let options: Options
        do {
            options = try Options(arguments: Array(CommandLine.arguments.dropFirst()))
        } catch {
            fail("\(error)")
        }
        if let language = options.language {
            Localizer.language = language
        }
        if options.help {
            print(Options.usage)
            return
        }

        let searchPaths = await AgentDetector.resolveSearchPaths()
        var overrides: [AgentKind: String] = [:]
        for kind in AgentKind.allCases {
            if let path = settings.commandOverride(for: kind) { overrides[kind] = path }
        }
        let detector = AgentDetector(searchPaths: searchPaths, overrides: overrides, ollamaURL: settings.ollamaURL)
        let detected = await detector.detectAll()

        if options.listAgents {
            print(L("에이전트 상태:"))
            for agent in detected {
                let label = AgentCatalog.spec(for: agent.kind).label
                var line = "  \(label) (\(agent.kind.rawValue)): \(agent.status.label)"
                if let version = agent.version { line += " \(version)" }
                print(line)
                if let path = agent.path { print("    \(path)") }
                if let hint = agent.hint { print("    \(hint)") }
            }
            return
        }

        guard let topic = options.topic?.trimmingCharacters(in: .whitespacesAndNewlines), !topic.isEmpty else {
            fail("\(L("토론 주제가 필요합니다. --topic 을 주세요."))\n\n\(Options.usage)")
        }

        var wanted: [(kind: AgentKind, model: String?)] = []
        if options.agents.isEmpty {
            wanted = detected.filter { $0.status == .ready }.map { ($0.kind, nil) }
            if wanted.isEmpty {
                fail(L("쓸 수 있는 에이전트가 없습니다. --list-agents 로 상태를 확인하세요."))
            }
        } else {
            for raw in options.agents {
                let parts = raw.split(separator: ":", maxSplits: 1).map(String.init)
                guard let kind = AgentKind(rawValue: parts[0]) else {
                    fail(L("모르는 에이전트입니다: %@", parts[0]))
                }
                wanted.append((kind, parts.count > 1 ? parts[1] : nil))
            }
        }

        var executables: [AgentKind: String] = [:]
        var participants: [Participant] = []
        for item in wanted {
            guard let found = detected.first(where: { $0.kind == item.kind }) else {
                fail(L("%@ 정보를 찾지 못했습니다.", item.kind.rawValue))
            }
            guard found.status == .ready else {
                var message = "\(AgentCatalog.spec(for: item.kind).label): \(found.status.label)"
                if let hint = found.hint { message += ". \(hint)" }
                fail(message)
            }
            if let path = found.path { executables[item.kind] = path }
            participants.append(Participant(kind: item.kind,
                                            name: AgentCatalog.spec(for: item.kind).label,
                                            model: item.model ?? settings.defaultModel(for: item.kind),
                                            permission: settings.defaultPermission(for: item.kind),
                                            webAccess: !options.noWeb))
        }

        // 가릴 파일 목록과 권한은 앱에서 정한 값을 그대로 따른다.
        let runtime = EngineRuntime(executables: executables,
                                    environment: ProcessRunner.childEnvironment(
                                        path: searchPaths.joined(separator: ProcessRunner.pathSeparator)),
                                    ollamaURL: settings.ollamaURL,
                                    protectedPatterns: settings.protectedPatterns)

        let storeRoot = options.home.map {
            URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true)
        } ?? SessionStore.defaultRoot
        let session = Session(topic: topic, background: options.background,
                              workFolder: options.folder, maxRounds: options.rounds)
        let engine = DebateEngine(session: session, store: SessionStore(root: storeRoot), runtime: runtime)
        for participant in participants { engine.addParticipant(participant) }

        print(L("토론: %@", topic))
        print(L("참가자: %@", participants.map(\.name).joined(separator: ", ")))
        engine.start()
        await run(engine, storeRoot: storeRoot)
    }

    /// 엔진이 멈출 때까지 새 발언을 한 번에 하나씩 찍고, 사용자가 필요한 순간마다 명령을 받는다.
    @MainActor
    static func run(_ engine: DebateEngine, storeRoot: URL,
                    readInput: (String) -> String? = ask) async {
        var printer = MessagePrinter()

        while true {
            printer.flush(engine.session.messages)
            let phase = engine.session.phase
            switch phase {
            case .needsUser:
                if let reason = engine.session.attention { print("\n== \(reason.title) ==") }
                if let line = readInput(L("명령 (Enter 계속, 중재 <내용>, 결정 <내용>, 마무리, 그만): ")) {
                    handle(line, engine: engine, phase: phase)
                } else {
                    print("\n\(L("입력이 없어 토론을 마무리합니다."))")
                    engine.finishNow()
                    if engine.session.phase == .needsUser { engine.stop() }
                }
            case .paused:
                if let line = readInput(L("멈췄습니다. Enter 계속, 그만: ")) {
                    handle(line, engine: engine, phase: phase)
                } else {
                    engine.stop()
                }
            case .awaitingApproval:
                if let document = engine.session.goalDocument {
                    print("\n== \(L("결과물 초안")) ==\n\n\(TerminalText.sanitized(document))\n")
                }
                if let line = readInput(L("승인(Enter), 수정 <내용>, 그만: ")) {
                    handle(line, engine: engine, phase: phase)
                } else {
                    print("\n\(L("입력이 없어 결과물을 승인합니다."))")
                    engine.approveDocument()
                }
            case .done:
                print("\n== \(L("끝났습니다")) ==")
                if let folder = engine.session.folderName {
                    print(L("저장 위치: %@", SessionStore(root: storeRoot).folderURL(folder).path))
                }
                return
            case .stopped:
                print("\n== \(L("멈췄습니다")) ==")
                return
            case .idle, .running, .finalizing:
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    @MainActor
    static func handle(_ line: String, engine: DebateEngine, phase: SessionPhase) {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        switch phase {
        case .needsUser:
            if text.isEmpty { engine.continueDebate() }
            else if text == "마무리" || lower == "finish" { engine.finishNow() } // l10n:ignore
            else if text == "그만" || lower == "stop" || lower == "quit" { engine.stop() } // l10n:ignore
            else if let body = stripPrefix(text, prefixes: ["중재 ", "moderate "]) { engine.moderate(body) } // l10n:ignore
            else if let body = stripPrefix(text, prefixes: ["결정 ", "rule "]) { engine.rule(body) } // l10n:ignore
            else { engine.moderate(text) }
        case .awaitingApproval:
            if text.isEmpty || text == "승인" || lower == "approve" { engine.approveDocument() } // l10n:ignore
            else if text == "그만" || lower == "stop" || lower == "quit" { engine.stop() } // l10n:ignore
            else if let body = stripPrefix(text, prefixes: ["수정 ", "revise "]) { engine.requestRevision(body) } // l10n:ignore
            else { engine.requestRevision(text) }
        case .paused:
            if text == "그만" || lower == "stop" || lower == "quit" { engine.stop() } else { engine.resume() } // l10n:ignore
        default:
            break
        }
    }

    static func stripPrefix(_ text: String, prefixes: [String]) -> String? {
        let lower = text.lowercased()
        for prefix in prefixes where lower.hasPrefix(prefix) {
            return String(text.dropFirst(prefix.count))
        }
        return nil
    }

    static func ask(_ prompt: String) -> String? {
        print(prompt, terminator: "")
        fflush(stdout)
        return readLine()
    }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        #if canImport(Darwin)
        Darwin.exit(2)
        #elseif canImport(Glibc)
        Glibc.exit(2)
        #elseif canImport(ucrt)
        ucrt.exit(2)
        #else
        fatalError(message)
        #endif
    }
}

/// 병렬 라운드에서도 발언이 섞이지 않게 한 번에 하나의 발언만 끝까지 출력한다.
struct MessagePrinter {
    var activeMessageID: UUID?
    var printed: [UUID: Int] = [:]
    var finished: Set<UUID> = []

    mutating func flush(_ messages: [Message],
                        write: (String, Bool) -> Void = { chunk, newline in
                            print(chunk, terminator: newline ? "\n" : "")
                            fflush(stdout)
                        }) {
        while true {
            let target: Message?
            if let activeID = activeMessageID,
               let active = messages.first(where: { $0.id == activeID }) {
                target = active
            } else {
                activeMessageID = nil
                target = messages.first { message in
                    !finished.contains(message.id) && (!message.text.isEmpty || !message.isStreaming)
                }
                activeMessageID = target?.id
            }
            guard let message = target else { return }

            let shown = printed[message.id] ?? 0
            let text = TerminalText.sanitized(message.text)
            if text.count > shown {
                if shown == 0 {
                    write("\n[\(Self.header(for: message))]\n", false)
                }
                let start = text.index(text.startIndex, offsetBy: shown)
                write(String(text[start...]), false)
                printed[message.id] = text.count
            }
            if message.isStreaming {
                return
            }
            finished.insert(message.id)
            activeMessageID = nil
            if !text.isEmpty {
                write("", true)
            }
        }
    }

    private static func header(for message: Message) -> String {
        switch message.kind {
        case .statement: return message.speakerName
        case .moderation: return L("사회자 중재")
        case .ruling: return L("사회자 결정")
        case .system: return L("안내")
        case .document: return L("결과물")
        }
    }
}

struct Options {
    var topic: String?
    var background = ""
    var agents: [String] = []
    var rounds = 4
    var folder: String?
    var home: String?
    var language: Language?
    var listAgents = false
    var help = false
    var noWeb = false

    static var usage: String {
        [
            L("사용법: ParleyCLI --topic <주제> [옵션]"),
            "",
            L("  --topic, -t <글>          토론 주제 (필수)"),
            L("  --background, -b <글>     배경 설명"),
            L("  --agent, -a <이름[:모델]> 참가자. 여러 번 쓸 수 있습니다. 예: claude, ollama:gemma"),
            L("  --rounds, -r <수>         최대 라운드. 0이면 제한 없음 (기본 4)"),
            L("  --folder, -f <경로>       작업 폴더"),
            L("  --home <경로>             토론 저장 위치 (기본 ~/Parley)"),
            L("  --language, -l <ko|en>    출력 언어 (기본 시스템 설정)"),
            L("  --no-web                  에이전트가 웹 페이지를 열지 못하게 합니다"),
            L("  --list-agents             설치된 에이전트와 상태만 보여 주고 끝냅니다"),
            L("  --help, -h                이 도움말"),
        ].joined(separator: "\n")
    }

    init(arguments: [String]) throws {
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            func next() throws -> String {
                index += 1
                guard index < arguments.count else { throw CLIError(L("%@ 뒤에 값이 없습니다", argument)) }
                return arguments[index]
            }
            switch argument {
            case "--topic", "-t": topic = try next()
            case "--background", "-b": background = try next()
            case "--agent", "-a": agents.append(try next())
            case "--rounds", "-r":
                let raw = try next()
                guard let value = Int(raw), value >= 0 else {
                    throw CLIError(L("라운드는 0 이상의 숫자여야 합니다: %@", raw))
                }
                rounds = value
            case "--folder", "-f": folder = try next()
            case "--home": home = try next()
            case "--language", "-l":
                let raw = try next().lowercased()
                guard let parsed = Language(rawValue: raw) else {
                    throw CLIError(L("언어는 ko 또는 en 이어야 합니다: %@", raw))
                }
                language = parsed
            case "--no-web": noWeb = true
            case "--list-agents": listAgents = true
            case "--help", "-h": help = true
            default: throw CLIError(L("모르는 옵션입니다: %@", argument))
            }
            index += 1
        }
    }
}

struct CLIError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
