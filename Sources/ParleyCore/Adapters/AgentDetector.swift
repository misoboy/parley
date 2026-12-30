import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum AgentStatus: String, Sendable, Codable {
    case ready         // 사용 가능
    case needsLogin    // 설치됐지만 로그인 필요
    case serverDown    // 설치됐지만 서버가 꺼져 있음 (ollama)
    case notInstalled  // 미설치
    case blocked       // 권한 제한을 지킬 수 없어 막아 둠

    public var label: String {
        switch self {
        case .ready: return L("사용 가능")
        case .needsLogin: return L("로그인 필요")
        case .serverDown: return L("서버 꺼짐")
        case .notInstalled: return L("미설치")
        case .blocked: return L("사용 막음")
        }
    }
}

public struct DetectedAgent: Identifiable, Sendable, Equatable {
    public let kind: AgentKind
    public var status: AgentStatus
    public var path: String?
    public var version: String?
    public var models: [String]
    /// 에이전트가 알려 준 모델 이름 (ID → 이름).
    public var modelLabels: [String: String] = [:]
    public var id: String { kind.rawValue }

    public func modelLabel(_ id: String) -> String {
        AgentCatalog.modelLabel(id, kind: kind, detected: modelLabels)
    }

    public var spec: AgentSpec { AgentCatalog.spec(for: kind) }

    /// 상태에 맞는 다음 행동 안내.
    public var hint: String? {
        switch status {
        case .ready: return nil
        case .needsLogin, .serverDown: return spec.loginHint
        case .notInstalled: return spec.installHint
        case .blocked: return spec.blockedNote
        }
    }
}

/// 이 맥에 설치된 에이전트를 찾는다. Orca의 설정 화면처럼 실행 파일, 버전, 로그인, 모델을 본다.
public struct AgentDetector: Sendable {
    public var searchPaths: [String]
    public var overrides: [AgentKind: String]
    public var ollamaURL: String
    public var homeDirectory: URL
    public var environment: [String: String]

    public init(searchPaths: [String], overrides: [AgentKind: String] = [:],
                ollamaURL: String = "http://localhost:11434",
                homeDirectory: URL = URL(fileURLWithPath: NSHomeDirectory()),
                environment: [String: String]? = nil) {
        self.searchPaths = searchPaths
        self.overrides = overrides
        self.ollamaURL = ollamaURL
        self.homeDirectory = homeDirectory
        self.environment = environment ?? ProcessRunner.childEnvironment(path: searchPaths.joined(separator: ProcessRunner.pathSeparator))
    }

    // MARK: 실행 파일 찾기

    /// 로그인 셸 경로. macOS는 zsh, Linux는 보통 bash나 sh이고 Windows에는 없을 수 있다.
    static func loginShell(environment: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        var candidates: [String] = []
        if let shell = environment["SHELL"], !shell.isEmpty { candidates.append(shell) }
        candidates += ["/bin/zsh", "/bin/bash", "/bin/sh"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Finder에서 띄운 앱은 셸 PATH를 못 받으므로 로그인 셸에 물어보고, 잘 알려진 위치도 더한다.
    public static func resolveSearchPaths() async -> [String] {
        var paths: [String] = []
        let home = NSHomeDirectory()
        if let env = ProcessInfo.processInfo.environment["PATH"] {
            paths += env.split(separator: Character(ProcessRunner.pathSeparator)).map(String.init)
        }
        if let shell = loginShell() {
            for flags in ["-lic", "-lc"] {
                if let out = await ProcessRunner.capture(executable: URL(fileURLWithPath: shell),
                                                         arguments: [flags, "printf '%s' \"$PATH\""],
                                                         timeout: 5),
                   out.exitCode == 0 {
                    // 셸 시작 문구가 섞일 수 있어 마지막 줄만 쓴다.
                    let last = out.stdout.split(separator: "\n").last.map(String.init) ?? ""
                    if last.contains("/") {
                        paths += last.split(separator: Character(ProcessRunner.pathSeparator)).map(String.init)
                        break
                    }
                }
            }
        }
        paths += ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.bun/bin",
                  "\(home)/.npm-global/bin", "\(home)/.cargo/bin", "\(home)/.grok/bin",
                  "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        var seen = Set<String>()
        return paths.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    public func locate(_ kind: AgentKind) -> String? {
        let fm = FileManager.default
        if let override = overrides[kind] {
            let expanded = (override as NSString).expandingTildeInPath
            return fm.isExecutableFile(atPath: expanded) ? expanded : nil
        }
        for dir in searchPaths {
            for binary in AgentCatalog.spec(for: kind).binaries {
                let candidate = (dir as NSString).appendingPathComponent(binary)
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: candidate, isDirectory: &isDir), !isDir.boolValue,
                   fm.isExecutableFile(atPath: candidate) {
                    return candidate
                }
            }
        }
        return nil
    }

    // MARK: 감지

    public func detectAll() async -> [DetectedAgent] {
        await withTaskGroup(of: (Int, DetectedAgent).self) { group in
            for (index, spec) in AgentCatalog.all.enumerated() {
                group.addTask { (index, await self.detect(spec.kind)) }
            }
            var results: [(Int, DetectedAgent)] = []
            for await item in group { results.append(item) }
            return results.sorted { $0.0 < $1.0 }.map { $0.1 }
        }
    }

    public func detect(_ kind: AgentKind) async -> DetectedAgent {
        let spec = AgentCatalog.spec(for: kind)
        let path = locate(kind)

        if kind == .ollama {
            // 실행 파일이 PATH에 없어도 서버가 떠 있으면 쓸 수 있다.
            let models = await ollamaModels()
            if path == nil && models == nil {
                return DetectedAgent(kind: kind, status: .notInstalled, path: nil, version: nil, models: [])
            }
            let version = path == nil ? nil : await version(at: path!)
            return DetectedAgent(kind: kind, status: models == nil ? .serverDown : .ready,
                                 path: path, version: version, models: models ?? [])
        }

        guard let path else {
            return DetectedAgent(kind: kind, status: .notInstalled, path: nil, version: nil, models: [])
        }
        if spec.blockedNote != nil {
            return DetectedAgent(kind: kind, status: .blocked, path: path, version: await version(at: path), models: [])
        }
        let url = URL(fileURLWithPath: path)
        async let versionTask = version(at: path)

        var status: AgentStatus = .ready
        var models = spec.staticModels
        var labels: [String: String] = [:]

        switch kind {
        case .claude:
            if let out = await ProcessRunner.capture(executable: url, arguments: ["auth", "status"],
                                                     environment: environment, timeout: 10) {
                if let loggedIn = Self.parseClaudeLoggedIn(out.stdout) {
                    status = loggedIn ? .ready : .needsLogin
                }
            }
        case .grok:
            if let out = await ProcessRunner.capture(executable: url, arguments: ["models"],
                                                     environment: environment, timeout: 10) {
                let parsed = Self.parseGrokModels(out.combined)
                if !parsed.models.isEmpty { models = parsed.models }
                if !parsed.authenticated { status = .needsLogin }
            }
        case .antigravity:
            // 로그인 여부는 종료 코드로만 본다 (출력에는 계정 이름이 있어 읽지 않는다).
            if let login = await ProcessRunner.capture(executable: url, arguments: ["login", "--status"],
                                                       environment: environment, timeout: 10),
               login.exitCode != 0 {
                status = .needsLogin
            } else if let out = await ProcessRunner.capture(executable: url, arguments: ["models"],
                                                            environment: environment, timeout: 20) {
                // 한 줄에 "ID<탭>이름". 한 줄도 없으면 로그인이 필요한 것으로 본다.
                let parsed = Self.parseAntigravityModels(out.stdout)
                models = parsed.map(\.id)
                labels = Dictionary(parsed.map { ($0.id, $0.label) }, uniquingKeysWith: { first, _ in first })
                if parsed.isEmpty { status = .needsLogin }
            }
        case .gemini:
            let hasKey = environment["GEMINI_API_KEY"] != nil || environment["GOOGLE_API_KEY"] != nil
            let creds = homeDirectory.appendingPathComponent(".gemini/oauth_creds.json").path
            if !hasKey && !FileManager.default.fileExists(atPath: creds) { status = .needsLogin }
        case .codex:
            let hasKey = environment["OPENAI_API_KEY"] != nil
            let creds = homeDirectory.appendingPathComponent(".codex/auth.json").path
            if !hasKey && !FileManager.default.fileExists(atPath: creds) { status = .needsLogin }
        case .ollama:
            break
        }

        return DetectedAgent(kind: kind, status: status, path: path, version: await versionTask, models: models,
                             modelLabels: labels)
    }

    private func version(at path: String) async -> String? {
        guard let out = await ProcessRunner.capture(executable: URL(fileURLWithPath: path),
                                                    arguments: ["--version"],
                                                    environment: environment, timeout: 8) else { return nil }
        let line = out.stdout.split(separator: "\n").first ?? out.stderr.split(separator: "\n").first
        return line.map { String($0).trimmingCharacters(in: .whitespaces) }
    }

    private func ollamaModels() async -> [String]? {
        guard let url = URL(string: ollamaURL)?.appendingPathComponent("api/tags") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 2
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return Self.parseOllamaTags(data)
    }

    // MARK: 출력 해석 (테스트 대상)

    static func parseClaudeLoggedIn(_ output: String) -> Bool? {
        guard let data = output.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return object["loggedIn"] as? Bool
    }

    /// `agy models` 출력: 한 줄에 "ID<탭>이름".
    static func parseAntigravityModels(_ output: String) -> [(id: String, label: String)] {
        output.components(separatedBy: "\n").compactMap { line in
            let parts = line.components(separatedBy: "\t")
            guard parts.count >= 2 else { return nil }
            let id = parts[0].trimmingCharacters(in: .whitespaces)
            let label = parts[1].trimmingCharacters(in: .whitespaces)
            guard !id.isEmpty, !id.contains(" ") else { return nil }
            return (id, label.isEmpty ? id : label)
        }
    }

    /// `grok models` 출력에서 로그인 여부와 모델 목록을 읽는다. 기본 모델이 맨 앞에 온다.
    static func parseGrokModels(_ output: String) -> (authenticated: Bool, models: [String]) {
        let lower = output.lowercased()
        let authenticated = !(lower.contains("not authenticated") || lower.contains("not signed in"))
        var models: [String] = []
        var defaultModel: String?
        for raw in output.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("* ") || line.hasPrefix("- ") else { continue }
            let isDefault = line.hasPrefix("* ")
            guard let name = line.dropFirst(2).split(separator: " ").first.map(String.init) else { continue }
            if isDefault { defaultModel = name } else { models.append(name) }
        }
        if let defaultModel { models.insert(defaultModel, at: 0) }
        return (authenticated, models)
    }

    static func parseOllamaTags(_ data: Data) -> [String]? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = object["models"] as? [[String: Any]] else { return nil }
        return models.compactMap { $0["name"] as? String }
    }
}
