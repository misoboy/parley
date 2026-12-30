import Foundation

/// 화면 테마. 기본은 다크이고, 라이트로 바꾸거나 시스템 설정을 따르게 할 수 있다.
public enum AppAppearance: String, Codable, Sendable, CaseIterable {
    case system, light, dark

    public var label: String {
        switch self {
        case .system: return L("시스템 설정")
        case .light: return L("라이트")
        case .dark: return L("다크")
        }
    }
}

/// 앱 설정. ~/Library/Application Support/Parley/settings.json 에 저장한다.
public struct AppSettings: Codable, Sendable, Equatable {
    /// 에이전트 실행 파일 경로를 직접 지정한 값. 비어 있으면 자동으로 찾는다.
    public var commandOverrides: [String: String]
    public var defaultModels: [String: String]
    public var defaultPermissions: [String: Permission]
    /// 새 토론의 최대 라운드. 0이면 무제한.
    public var maxRounds: Int
    public var ollamaURL: String
    /// 작업 폴더 안에서 에이전트에게 보여 주지 않을 파일 이름 패턴. 키나 비밀번호가 토론 기록으로 새지 않게 한다.
    public var protectedPatterns: [String]
    public var recentWorkFolders: [String]
    public var appearance: AppAppearance
    /// 화면과 새 토론의 언어. 기본은 맥의 언어 설정을 따른다.
    public var language: AppLanguage

    /// 0.2.1까지의 기본값. 손대지 않고 쓰던 사람은 새 기본값으로 옮긴다.
    static let earlierDefaultPatterns = [
        ".env", ".env.*", "*.pem", "*.key", "*.p12", "*.pfx", "*.keystore", "*.jks",
        "id_rsa*", "id_ed25519*", ".netrc", ".npmrc", ".pypirc",
        "*secret*", "*credential*",
    ]

    public static let defaultProtectedPatterns = [
        ".env", ".env.*", "*.pem", "*.key", "*.p12", "*.pfx", "*.keystore", "*.jks",
        "id_rsa*", "id_ed25519*", ".netrc", ".npmrc", ".pypirc",
        "*secret*", "*credential*",
        "id_ecdsa*", "id_dsa*", ".envrc", "*.p8", "*.ppk", ".pgpass", ".htpasswd", "*.tfstate", "*.kdbx",
    ]

    public init() {
        commandOverrides = [:]
        defaultModels = [:]
        defaultPermissions = [:]
        maxRounds = 4
        ollamaURL = "http://localhost:11434"
        protectedPatterns = Self.defaultProtectedPatterns
        recentWorkFolders = []
        appearance = .dark
        language = .system
    }

    // 예전 설정 파일에 없는 항목은 기본값으로 채운다.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        commandOverrides = try c.decodeIfPresent([String: String].self, forKey: .commandOverrides) ?? [:]
        defaultModels = try c.decodeIfPresent([String: String].self, forKey: .defaultModels) ?? [:]
        defaultPermissions = try c.decodeIfPresent([String: Permission].self, forKey: .defaultPermissions) ?? [:]
        maxRounds = try c.decodeIfPresent(Int.self, forKey: .maxRounds) ?? 4
        ollamaURL = try c.decodeIfPresent(String.self, forKey: .ollamaURL) ?? "http://localhost:11434"
        protectedPatterns = try c.decodeIfPresent([String].self, forKey: .protectedPatterns) ?? Self.defaultProtectedPatterns
        if protectedPatterns == Self.earlierDefaultPatterns { protectedPatterns = Self.defaultProtectedPatterns }
        recentWorkFolders = try c.decodeIfPresent([String].self, forKey: .recentWorkFolders) ?? []
        appearance = (try? c.decodeIfPresent(AppAppearance.self, forKey: .appearance)) ?? .dark
        language = (try? c.decodeIfPresent(AppLanguage.self, forKey: .language)) ?? .system
    }

    /// 최근에 쓴 작업 폴더를 맨 앞에 기록한다. 최대 8개.
    public mutating func noteWorkFolder(_ path: String) {
        recentWorkFolders.removeAll { $0 == path }
        recentWorkFolders.insert(path, at: 0)
        if recentWorkFolders.count > 8 { recentWorkFolders = Array(recentWorkFolders.prefix(8)) }
    }

    public func commandOverride(for kind: AgentKind) -> String? {
        let value = commandOverrides[kind.rawValue]?.trimmingCharacters(in: .whitespaces)
        return (value?.isEmpty ?? true) ? nil : value
    }

    public func defaultModel(for kind: AgentKind) -> String? {
        let value = defaultModels[kind.rawValue]
        return (value?.isEmpty ?? true) ? nil : value
    }

    public func defaultPermission(for kind: AgentKind) -> Permission {
        let wanted = defaultPermissions[kind.rawValue] ?? .read
        // 펜은 기본값으로 주지 않는다. 사용자가 세션 안에서 직접 건넨다.
        let capped = min(wanted, .read)
        return min(capped, AgentCatalog.spec(for: kind).maxPermission)
    }

    // MARK: 저장

    public static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Parley", isDirectory: true)
    }

    public static var fileURL: URL { supportDirectory.appendingPathComponent("settings.json") }

    public static func load(from url: URL = fileURL) -> AppSettings {
        guard let data = try? Data(contentsOf: url),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return settings
    }

    public func save(to url: URL = AppSettings.fileURL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(self) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
