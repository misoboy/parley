import Foundation

/// 에이전트의 글에 든 링크는 믿을 수 없다. 누르면 앱이나 로컬 파일이 열리는 주소를 막고 웹 주소만 남긴다.
public enum SafeLink {
    public static func allows(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return false }
        return !(url.host ?? "").isEmpty
    }

    /// 허용하지 않는 링크를 보통 글로 바꾼다.
    public static func strippingUnsafeLinks(_ text: AttributedString) -> AttributedString {
        var result = text
        for run in text.runs {
            if let url = run.link, !allows(url) { result[run.range].link = nil }
        }
        return result
    }
}
