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
        let options: Options
        do {
            options = try Options(arguments: Array(CommandLine.arguments.dropFirst()))
        } catch {
            fail("\(error)")
        }
        if options.help {
            print(Options.usage)
            return
        }

        let searchPaths = await AgentDetector.resolveSearchPaths()
        let detector = AgentDetector(searchPaths: searchPaths)
        let detected = await detector.detectAll()

        if options.listAgents {
            print("에이전트 상태:")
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
            fail("토론 주제가 필요합니다. --topic 을 주세요.\n\n\(Options.usage)")
        }

        var wanted: [(kind: AgentKind, model: String?)] = []
        if options.agents.isEmpty {
            wanted = detected.filter { $0.status == .ready }.map { ($0.kind, nil) }
            if wanted.isEmpty { fail("쓸 수 있는 에이전트가 없습니다. --list-agents 로 상태를 확인하세요.") }
        } else {
            for raw in options.agents {
                let parts = raw.split(separator: ":", maxSplits: 1).map(String.init)
                guard let kind = AgentKind(rawValue: parts[0]) else {
                    fail("모르는 에이전트입니다: \(parts[0])")
                }
                wanted.append((kind, parts.count > 1 ? parts[1] : nil))
            }
        }

        var executables: [AgentKind: String] = [:]
        var participants: [Participant] = []
        for item in wanted {
            guard let found = detected.first(where: { $0.kind == item.kind }) else {
                fail("\(item.kind.rawValue) 정보를 찾지 못했습니다.")
            }
            guard found.status == .ready else {
                var message = "\(AgentCatalog.spec(for: item.kind).label): \(found.status.label)"
                if let hint = found.hint { message += ". \(hint)" }
                fail(message)
            }
            if let path = found.path { executables[item.kind] = path }
            participants.append(Participant(kind: item.kind,
                                            name: AgentCatalog.spec(for: item.kind).label,
                                            model: item.model))
        }

        var runtime = EngineRuntime(executables: executables,
                                    environment: ProcessRunner.childEnvironment(
                                        path: searchPaths.joined(separator: ProcessRunner.pathSeparator)))
        runtime.ollamaURL = AppSettings.load().ollamaURL

        let storeRoot = options.home.map {
            URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true)
        } ?? SessionStore.defaultRoot
        let session = Session(topic: topic, background: options.background,
                              workFolder: options.folder, maxRounds: options.rounds)
        let engine = DebateEngine(session: session, store: SessionStore(root: storeRoot), runtime: runtime)
        for participant in participants { engine.addParticipant(participant) }

        print("토론: \(topic)")
        print("참가자: \(participants.map(\.name).joined(separator: ", "))")
        engine.start()
        await run(engine, storeRoot: storeRoot)
    }

    /// 엔진이 멈출 때까지 새 발언을 찍고, 사용자가 필요한 순간에 명령을 받는다.
    @MainActor
    static func run(_ engine: DebateEngine, storeRoot: URL) async {
        var printed: [UUID: Int] = [:]
        var finished: Set<UUID> = []
        var lastPhase: SessionPhase = .idle

        while true {
            printMessages(engine.session, printed: &printed, finished: &finished)
            let phase = engine.session.phase
            if phase != lastPhase {
                lastPhase = phase
                switch phase {
                case .needsUser:
                    if let reason = engine.session.attention { print("\n== \(reason.title) ==") }
                    if let line = ask("명령 (Enter 계속, 중재 <내용>, 결정 <내용>, 마무리, 그만): ") {
                        handle(line, engine: engine, phase: phase)
                    } else {
                        print("\n입력이 없어 토론을 마무리합니다.")
                        engine.finishNow()
                        if engine.session.phase == .needsUser { engine.stop() }
                    }
                case .paused:
                    if let line = ask("멈췄습니다. Enter 계속, 그만: ") {
                        handle(line, engine: engine, phase: phase)
                    } else {
                        engine.stop()
                    }
                case .awaitingApproval:
                    if let document = engine.session.goalDocument {
                        print("\n== 결과물 초안 ==\n\n\(document)\n")
                    }
                    if let line = ask("승인(Enter), 수정 <내용>, 그만: ") {
                        handle(line, engine: engine, phase: phase)
                    } else {
                        print("\n입력이 없어 결과물을 승인합니다.")
                        engine.approveDocument()
                    }
                case .done:
                    print("\n== 끝났습니다 ==")
                    if let folder = engine.session.folderName {
                        print("저장 위치: \(SessionStore(root: storeRoot).folderURL(folder).path)")
                    }
                case .stopped:
                    print("\n== 멈췄습니다 ==")
                default:
                    break
                }
            }
            if engine.session.phase == .done || engine.session.phase == .stopped { break }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        printMessages(engine.session, printed: &printed, finished: &finished)
    }

    @MainActor
    static func handle(_ line: String, engine: DebateEngine, phase: SessionPhase) {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        switch phase {
        case .needsUser:
            if text.isEmpty { engine.continueDebate() }
            else if text == "마무리" { engine.finishNow() }
            else if text == "그만" { engine.stop() }
            else if text.hasPrefix("중재 ") { engine.moderate(String(text.dropFirst(3))) }
            else if text.hasPrefix("결정 ") { engine.rule(String(text.dropFirst(3))) }
            else { engine.moderate(text) }
        case .awaitingApproval:
            if text.isEmpty || text == "승인" { engine.approveDocument() }
            else if text == "그만" { engine.stop() }
            else if text.hasPrefix("수정 ") { engine.requestRevision(String(text.dropFirst(3))) }
            else { engine.requestRevision(text) }
        case .paused:
            if text == "그만" { engine.stop() } else { engine.resume() }
        default:
            break
        }
    }

    /// 아직 찍지 않은 부분만 이어서 찍는다. 스트리밍 중인 발언은 자라난 만큼만 나간다.
    static func printMessages(_ session: Session, printed: inout [UUID: Int], finished: inout Set<UUID>) {
        for message in session.messages {
            let shown = printed[message.id] ?? 0
            let text = message.text
            if text.count > shown {
                if shown == 0 {
                    switch message.kind {
                    case .statement: print("\n[\(message.speakerName)]")
                    case .moderation: print("\n[사회자 중재]")
                    case .ruling: print("\n[사회자 결정]")
                    case .system: print("\n[안내]")
                    case .document: print("\n[결과물]")
                    }
                }
                print(String(text[text.index(text.startIndex, offsetBy: shown)...]), terminator: "")
                printed[message.id] = text.count
            }
            if !message.isStreaming && !finished.contains(message.id) {
                finished.insert(message.id)
                if !message.text.isEmpty { print() }
            }
        }
    }

    static func ask(_ prompt: String) -> String? {
        print(prompt, terminator: "")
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

struct Options {
    var topic: String?
    var background = ""
    var agents: [String] = []
    var rounds = 4
    var folder: String?
    var home: String?
    var listAgents = false
    var help = false

    static let usage = """
    사용법: ParleyCLI --topic <주제> [옵션]

      --topic, -t <글>          토론 주제 (필수)
      --background, -b <글>     배경 설명
      --agent, -a <이름[:모델]> 참가자. 여러 번 쓸 수 있습니다. 예: claude, ollama:gemma
      --rounds, -r <수>         최대 라운드. 0이면 제한 없음 (기본 4)
      --folder, -f <경로>       작업 폴더
      --home <경로>             토론 저장 위치 (기본 ~/Parley)
      --list-agents             설치된 에이전트와 상태만 보여 주고 끝냅니다
      --help, -h                이 도움말
    """

    init(arguments: [String]) throws {
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            func next() throws -> String {
                index += 1
                guard index < arguments.count else { throw CLIError("\(argument) 뒤에 값이 없습니다") }
                return arguments[index]
            }
            switch argument {
            case "--topic", "-t": topic = try next()
            case "--background", "-b": background = try next()
            case "--agent", "-a": agents.append(try next())
            case "--rounds", "-r":
                let raw = try next()
                guard let value = Int(raw), value >= 0 else {
                    throw CLIError("라운드는 0 이상의 숫자여야 합니다: \(raw)")
                }
                rounds = value
            case "--folder", "-f": folder = try next()
            case "--home": home = try next()
            case "--list-agents": listAgents = true
            case "--help", "-h": help = true
            default: throw CLIError("모르는 옵션입니다: \(argument)")
            }
            index += 1
        }
    }
}

struct CLIError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
