import Foundation

/// 작업 폴더를 훑어 가릴 파일과 보여 줄 파일 목록을 만든다.
public enum WorkspaceScan {
    /// 덩치가 크고 토론에 쓸모없는 폴더. 안으로 들어가지 않는다.
    public static let heavyFolders: Set<String> = [
        ".git", ".venv", "venv", "node_modules", ".build", "build", "dist", "Pods", "DerivedData",
        "__pycache__", ".pytest_cache", ".idea", ".vscode", ".next", ".gradle", "target",
    ]

    public static func matchesAny(_ name: String, patterns: [String]) -> Bool {
        patterns.contains { fnmatch($0, name, FNM_CASEFOLD) == 0 }
    }

    /// 심볼릭 링크를 모두 푼 경로. Foundation의 풀이는 /private 를 떼어 버려서 realpath를 쓴다.
    public static func realPath(_ url: URL) -> String {
        guard let resolved = realpath(url.path, nil) else { return url.path }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    private static func walk(_ root: URL, maxDepth: Int, visitLimit: Int,
                             visit: (_ relative: String, _ name: String, _ isDirectory: Bool) -> Bool) {
        var visited = 0
        func descend(_ folder: URL, _ prefix: String, _ depth: Int) {
            guard depth <= maxDepth, visited < visitLimit,
                  let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
            for name in names.sorted() {
                visited += 1
                if visited > visitLimit { return }
                let url = folder.appendingPathComponent(name)
                var isDir: ObjCBool = false
                // 링크는 따라가지 않는다. 폴더 밖으로 나가거나 돌고 도는 것을 막는다.
                let isLink = (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? false
                FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
                let relative = prefix.isEmpty ? name : prefix + "/" + name
                let goDeeper = visit(relative, name, isDir.boolValue)
                if goDeeper && isDir.boolValue && !isLink { descend(url, relative, depth + 1) }
            }
        }
        descend(root, "", 0)
    }

    /// 가릴 패턴에 걸리는 파일과 폴더의 절대 경로. 글롭을 못 쓰는 에이전트에게 하나씩 넘긴다.
    /// 덩치 큰 폴더는 안을 훑는 대신 폴더째로 넣는다.
    public static func protectedPaths(in root: URL, patterns: [String], visitLimit: Int = 50_000) -> [String] {
        let base = realPath(root)
        var result: [String] = []
        walk(root, maxDepth: 12, visitLimit: visitLimit) { relative, name, isDirectory in
            if matchesAny(name, patterns: patterns) || (isDirectory && heavyFolders.contains(name)) {
                result.append(base + "/" + relative)
                return false
            }
            return true
        }
        return result
    }

    /// 에이전트에게 보여 줄 파일 목록(상대 경로). 가릴 파일과 덩치 큰 폴더는 뺀다.
    public static func fileListing(in root: URL, patterns: [String], limit: Int = 300, maxDepth: Int = 4) -> [String] {
        var result: [String] = []
        walk(root, maxDepth: maxDepth, visitLimit: 20_000) { relative, name, isDirectory in
            if name == ".DS_Store" || matchesAny(name, patterns: patterns) { return false }
            if isDirectory { return !heavyFolders.contains(name) }
            if result.count < limit { result.append(relative) }
            return false
        }
        return result
    }
}
