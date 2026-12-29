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
