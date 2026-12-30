import Foundation
import Testing
@testable import ParleyCore

@Suite struct SecurityTests {
    @Test func 링크는_웹_주소만_남긴다() throws {
        for safe in ["https://example.com/a", "http://example.com"] { #expect(SafeLink.allows(URL(string: safe)!)) }
        for unsafe in ["file:///System/Applications/Calculator.app", "x-evil://run", "run.command", "javascript:alert(1)", "https:"] {
            #expect(!SafeLink.allows(URL(string: unsafe)!))
        }
        #if canImport(Darwin) // 마크다운 해석은 애플 플랫폼에만 있다
        let text = try AttributedString(markdown: "[앱](file:///a.app) 과 [웹](https://example.com)")
        let cleaned = SafeLink.strippingUnsafeLinks(text)
        #expect(cleaned.runs.compactMap(\.link).map(\.absoluteString) == ["https://example.com"])
        #expect(String(cleaned.characters) == "앱 과 웹")
        #endif
    }

    @Test func 괄호가_든_패턴도_규칙이_된다() {
        var request = TurnRequest(kind: .claude, permission: .read, prompt: "x")
        request.protectedPatterns = ["key(1).txt"]
        #expect(request.denyRules(tools: ["Read"]) == ["Read(key?1?.txt)", "Read(**/key?1?.txt)"])
    }

    @Test func 웹을_끄면_웹_도구를_주지_않는다() throws {
        for permission in [Permission.read, .edit, .run] {
            var request = TurnRequest(kind: .claude, permission: permission, prompt: "x")
            #expect(ClaudeAdapter.arguments(for: request, sandboxSettingsPath: "/s").joined().contains("WebFetch"))
            #expect(GrokAdapter.arguments(for: request).joined().contains("web_fetch"))
            request.webAccess = false
            let claude = ClaudeAdapter.arguments(for: request, sandboxSettingsPath: "/s")
            #expect(!claude.joined().contains("Web") && !claude.contains("--allowedTools"))
            let grok = GrokAdapter.arguments(for: request)
            #expect(!grok.joined().contains("web_") && grok.contains("--disable-web-search"))
            let agy = AntigravityAdapter.settings(for: request, protectedPaths: [])
            #expect(((agy["permissions"] as! [String: Any])["deny"] as! [String]).contains("read_url(*)"))
        }
    }

    @Test func 웹_설정은_저장되고_예전_기록은_켜진_것으로_읽는다() throws {
        var participant = Participant(kind: .claude, name: "가")
        let before = try JSONEncoder().encode(participant)
        #expect(!String(decoding: before, as: UTF8.self).contains("webDisabled"))
        #expect(try JSONDecoder().decode(Participant.self, from: before).webAccess)
        participant.webAccess = false
        #expect(try JSONDecoder().decode(Participant.self, from: JSONEncoder().encode(participant)).webAccess == false)
    }

    @Test func 막아_둔_에이전트는_실행하지_않는다() async throws {
        let bin = FileManager.default.temporaryDirectory.appendingPathComponent("parley-codex-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: bin) }
        let codex = bin.appendingPathComponent("codex")
        try ProcessRunner.holdingLaunches { try "#!/bin/sh\necho 1.0\n".write(to: codex, atomically: true, encoding: .utf8) }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: codex.path)
        let detector = AgentDetector(searchPaths: [bin.path], environment: ["PATH": "/usr/bin:/bin", "OPENAI_API_KEY": "x"])
        #expect(await detector.detect(.codex).status == .blocked)
        // 예전 토론에 남은 참가자로도 돌지 않는다.
        let request = TurnRequest(kind: .codex, prompt: "x", executable: codex.path)
        await #expect(throws: AdapterError.self) { for try await _ in PlainCLIAdapter().run(request) {} }
    }

    @Test func 너무_큰_폴더는_다_훑지_못했다고_알린다() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("parley-big-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for index in 0..<5 { try "x".write(to: root.appendingPathComponent("f\(index)"), atomically: true, encoding: .utf8) }
        #expect(WorkspaceScan.scanProtected(in: root, patterns: []).complete)
        #expect(!WorkspaceScan.scanProtected(in: root, patterns: [], visitLimit: 3).complete)
    }

    @Test func 토론_폴더는_본인만_읽는다() throws {
        let store = SessionStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("parley-mode-\(UUID().uuidString)"))
        defer { try? FileManager.default.removeItem(at: store.root) }
        var session = Session(topic: "주제")
        store.assignFolder(to: &session)
        store.save(session)
        let attributes = try FileManager.default.attributesOfItem(atPath: store.folderURL(session.folderName!).path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o700)
    }

    @Test func 손대지_않은_예전_가릴_목록은_새_기본값으로_바뀐다() throws {
        var settings = AppSettings()
        settings.protectedPatterns = AppSettings.earlierDefaultPatterns
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)).protectedPatterns
                == AppSettings.defaultProtectedPatterns)
        settings.protectedPatterns = ["mine"]
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)).protectedPatterns == ["mine"])
    }

    #if os(macOS)
    /// 진짜 샌드박스로 확인한다. 이름의 대소문자, 링크, 이름 바꾸기로 피할 수 없어야 한다.
    @Test func 커널_샌드박스는_이름을_바꿔도_막는다() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("parley 샌드박스-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("sub"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for file in [".env", "sub/server.pem", "key(1).txt", "b2.dat", "비밀.txt"] {
            try "HIDDEN".write(to: root.appendingPathComponent(file), atomically: true, encoding: .utf8)
        }
        try "OPEN".write(to: root.appendingPathComponent("readme.md"), atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(atPath: root.appendingPathComponent("notes.txt").path, withDestinationPath: ".env")
        var request = TurnRequest(kind: .antigravity, permission: .read, prompt: "x", cwd: root, executable: "/bin/sh")
        request.protectedPatterns = [".env", "*.pem", "key(1).txt", "b[0-9].dat", "비밀*"]
        let launch = AntigravityAdapter.launch(request, arguments: [])
        #expect(launch.request.executable == KernelSandbox.launcher && launch.arguments.contains("--no-server"))
        func shell(_ script: String) async -> String {
            let real = WorkspaceScan.realPath(root)
            let out = await ProcessRunner.capture(executable: URL(fileURLWithPath: KernelSandbox.launcher),
                                                  arguments: ["-p", launch.arguments[1], "/bin/sh", "-c", "cd '\(real)' && " + script])
            return out?.combined ?? ""
        }
        #expect(await shell("cat readme.md").contains("OPEN"))
        for name in [".env", ".ENV", "sub/SERVER.PEM", "notes.txt", "key(1).txt", "B2.dat", "비밀.txt"] {
            #expect(await shell("cat '\(name)'").contains("HIDDEN") == false, "\(name)")
        }
        #expect(await shell("mv .env x.txt; cat x.txt; ln .env y.txt; cat y.txt; echo z > .ENV").contains("HIDDEN") == false)
        #expect(try String(contentsOf: root.appendingPathComponent(".env"), encoding: .utf8) == "HIDDEN")
        // 실행 단계는 agy가 스스로 샌드박스를 만들어야 해서 감싸지 않는다.
        request.permission = .run
        #expect(AntigravityAdapter.launch(request, arguments: []).request.executable == "/bin/sh")
    }
    #endif
}
