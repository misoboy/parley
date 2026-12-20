import Foundation
import Testing
@testable import ParleyCore

/// 끝나는 순간의 마지막 출력을 잃어버린 적이 있다. 여러 개를 동시에 여러 번 돌려 확인한다.
@Test func outputIsNeverCutShort() async {
    let shell = URL(fileURLWithPath: "/bin/sh")
    var lost = 0
    for _ in 0..<40 {
        lost += await withTaskGroup(of: Int.self) { group in
            for _ in 0..<16 {
                group.addTask {
                    let out = await ProcessRunner.capture(executable: shell, arguments: ["-c", "printf 0123456789; printf 고장 >&2"], timeout: 30)
                    return out?.stdout == "0123456789" && out?.stderr == "고장" ? 0 : 1
                }
            }
            for _ in 0..<4 {
                group.addTask {
                    do {
                        for try await _ in ProcessRunner.lines(executable: shell, arguments: ["-c", "printf 고장 >&2; exit 3"]) {}
                        return 1
                    } catch { return error.localizedDescription == "고장" ? 0 : 1 }
                }
            }
            return await group.reduce(0, +)
        }
    }
    #expect(lost == 0)
}

/// 뒤에 남은 자식이 출력을 붙잡고 있어도 시간 안에 돌아온다.
@Test func leftoverChildDoesNotHang() async {
    let started = Date()
    _ = await ProcessRunner.capture(executable: URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", "sleep 20 & echo hi"], timeout: 1)
    #expect(Date().timeIntervalSince(started) < 8)
}

/// 입력을 다 읽기 전에 끝나는 프로그램에 써도 앱이 꺼지지 않는다. (SIGPIPE)
@Test func earlyExitWhileWritingDoesNotCrash() async {
    let prompt = String(repeating: "가나다라", count: 100_000)
    for _ in 0..<20 {
        do {
            for try await _ in ProcessRunner.lines(executable: URL(fileURLWithPath: "/bin/sh"),
                                                   arguments: ["-c", "printf 고장 >&2; exit 3"], stdin: prompt) {}
            Issue.record("오류가 나야 한다")
        } catch { #expect(error.localizedDescription == "고장") }
    }
}

/// 프로세스가 끝나기 전에 먼저 나온 줄이 바로 전달되어야 한다.
@Test func linesArriveBeforeProcessExits() async throws {
    let shell = URL(fileURLWithPath: "/bin/sh")
    let started = Date()
    var firstElapsed: TimeInterval?
    var received: [String] = []

    for try await line in ProcessRunner.lines(
        executable: shell,
        arguments: ["-c", "printf 'first\\n'; sleep 1.5; printf 'second\\n'"]
    ) {
        if firstElapsed == nil {
            firstElapsed = Date().timeIntervalSince(started)
        }
        received.append(line)
    }

    let elapsed = try #require(firstElapsed)
    #expect(received == ["first", "second"])
    #expect(elapsed < 0.8)
}
