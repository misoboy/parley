import Foundation

/// 화면과 토론에 쓰는 언어.
public enum Language: String, Codable, Sendable, CaseIterable {
    case korean = "ko"
    case english = "en"
}

/// 설정에서 고르는 언어. 시스템 설정을 따르거나 하나로 고정한다.
public enum AppLanguage: String, Codable, Sendable, CaseIterable {
    case system
    case korean = "ko"
    case english = "en"

    /// 언어 이름은 그 언어로 적는다. 지금 화면이 무슨 언어든 자기 언어를 찾을 수 있어야 한다.
    public var label: String {
        switch self {
        case .system: return L("시스템 설정")
        case .korean: return "한국어"
        case .english: return "English"
        }
    }
}

/// 지금 쓰는 언어. 앱이 시작할 때와 설정을 바꿀 때 정한다.
/// 기본은 한국어다. 원문이 한국어이고, 테스트가 실행 환경의 언어에 흔들리지 않게 하기 위해서다.
public enum Localizer {
    private static let lock = NSLock()
    private static var stored: Language = .korean

    public static var language: Language {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }

    /// 설정값을 실제 언어로 바꾼다. 시스템 설정이면 맥의 선호 언어가 한국어일 때만 한국어, 아니면 영어.
    public static func resolve(_ setting: AppLanguage, preferred: [String] = Locale.preferredLanguages) -> Language {
        switch setting {
        case .korean: return .korean
        case .english: return .english
        case .system: return (preferred.first ?? "en").lowercased().hasPrefix("ko") ? .korean : .english
        }
    }
}

/// 화면 문구를 지금 언어로 돌려준다. 원문(키)은 한국어이고, 영어는 `EnglishTable`에서 찾는다.
/// 번역이 없으면 한국어를 그대로 돌려준다. 빠진 번역은 테스트가 잡는다.
public func L(_ korean: String) -> String {
    L(korean, in: Localizer.language)
}

public func L(_ korean: String, in language: Language) -> String {
    guard language == .english else { return korean }
    return EnglishTable.all[korean] ?? korean
}

/// 값이 들어가는 문구. 원문에 `%@`(글)와 `%lld`(정수)를 쓰고, 영어에서 순서가 바뀌면 `%1$@`, `%2$lld`처럼 번호를 붙인다.
public func L(_ korean: String, _ arguments: CVarArg...) -> String {
    String(format: L(korean, in: Localizer.language), arguments: arguments)
}

/// 토론에 속한 글(진행 알림, 기록 파일)은 화면 언어가 아니라 그 토론의 언어로 쓴다.
public func L(_ korean: String, in language: Language, _ arguments: CVarArg...) -> String {
    String(format: L(korean, in: language), arguments: arguments)
}

/// 같은 한국어가 자리에 따라 다른 영어가 될 때 쓴다. 예: "일시정지"는 버튼에서는 Pause, 상태 표시에서는 Paused.
/// 표에는 `"일시정지#button": "Pause"`처럼 `원문#자리`로 적는다. 그 항목이 없으면 자리 없는 번역을 쓴다.
public func L(_ korean: String, context: String, _ arguments: CVarArg...) -> String {
    let language = Localizer.language
    let format = language == .english ? (EnglishTable.all["\(korean)#\(context)"] ?? L(korean, in: language)) : korean
    return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}

/// 한국어 원문에서 영어로 가는 표. 영역별 파일(`English+*.swift`)에 나눠 적고 여기서 합친다.
/// 같은 원문이 여러 파일에 있으면 먼저 나온 번역을 쓴다.
public enum EnglishTable {
    public static let all: [String: String] = {
        var merged: [String: String] = [:]
        for table in [engine, core, shell, agentViews, sessionViews, cli] {
            for (korean, english) in table where merged[korean] == nil { merged[korean] = english }
        }
        return merged
    }()
}
