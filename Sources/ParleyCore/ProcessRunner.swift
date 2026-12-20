import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public struct ProcessFailure: Error, LocalizedError, Sendable {
    public let exitCode: Int32
    public let stderr: String
    public var errorDescription: String? {
        let trimmed = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? L("프로세스가 코드 %lld로 끝났습니다", Int(exitCode)) : trimmed
    }
}

/// 한 번에 모으는 데이터를 여러 스레드에서 안전하게 쌓는다.
final class LockedData: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    func append(_ chunk: Data) { lock.lock(); data.append(chunk); lock.unlock() }
    var string: String {
        lock.lock(); defer { lock.unlock() }
        return String(decoding: data, as: UTF8.self)
    }
}

public enum ProcessRunner {
    /// PATH 목록을 나누는 문자. Windows는 세미콜론을 쓴다.
    public static var pathSeparator: String {
        #if os(Windows)
        return ";"
        #else
        return ":"
        #endif
    }

    /// 자식 프로세스에 넘길 환경. 상위 Claude Code 세션 표시는 지우고 PATH는 찾아 둔 값으로 채운다.
    public static func childEnvironment(path: String? = nil) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        for key in ["CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_SSE_PORT", "CLAUDE_CODE_SESSION_ID"] {
            env.removeValue(forKey: key)
        }
        if let path { env["PATH"] = path }
        return env
    }

    /// 프로세스를 끝낸다. 리눅스에서는 스레드의 시그널 마스크를 물려받아 SIGTERM을 막아 둔
    /// 자식이 있어, 잠시 뒤에도 살아 있으면 강제로 끝낸다.
    private static func stop(_ process: Process) {
        guard process.isRunning else { return }
        process.terminate()
        #if os(Linux)
        let pid = process.processIdentifier
        guard pid > 0 else { return }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
            if process.isRunning { _ = Glibc.kill(pid, SIGKILL) }
        }
        #endif
    }

    /// 실행하고 표준 출력을 줄 단위로 흘려보낸다. 스트림을 버리면 프로세스를 끝낸다.
    public static func lines(executable: URL, arguments: [String], cwd: URL? = nil,
                             environment: [String: String]? = nil,
                             stdin: String? = nil) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            if let cwd { process.currentDirectoryURL = cwd }
            process.environment = environment ?? childEnvironment()

            let outPipe = Pipe()
            let errPipe = Pipe()
            let inPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe
            process.standardInput = inPipe
            // 다 읽기 전에 끝난 프로그램에 쓰면 SIGPIPE로 앱이 꺼진다. 신호 대신 쓰기 오류로 받는다.
            #if canImport(Darwin)
            _ = fcntl(inPipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
            #elseif canImport(Glibc)
            _ = Glibc.signal(SIGPIPE, SIG_IGN)
            #endif

            let exited = watchExit(process)
            do {
                try process.run()
            } catch {
                exited.leave()
                continuation.finish(throwing: error)
                return
            }
            let errData = LockedData()
            let errDone = DispatchGroup()
            drain(errPipe, into: errData, errDone)

            if let stdin, let data = stdin.data(using: .utf8) {
                try? inPipe.fileHandleForWriting.write(contentsOf: data)
            }
            try? inPipe.fileHandleForWriting.close()

            // availableData는 파이프에 바이트가 들어오는 즉시 돌려주므로 실시간 출력을 유지한다.
            let cancelled = LockedFlag()
            Thread.detachNewThread {
                let handle = outPipe.fileHandleForReading
                var buffer = Data()
                let newline = UInt8(ascii: "\n")
                let carriageReturn = UInt8(ascii: "\r")
                while !cancelled.isSet {
                    let chunk = handle.availableData
                    if chunk.isEmpty { break }
                    buffer.append(chunk)
                    while let cut = buffer.firstIndex(of: newline) {
                        var lineBytes = buffer[buffer.startIndex..<cut]
                        if lineBytes.last == carriageReturn { lineBytes = lineBytes.dropLast() }
                        continuation.yield(String(decoding: lineBytes, as: UTF8.self))
                        buffer.removeSubrange(buffer.startIndex...cut)
                    }
                }
                if !cancelled.isSet && !buffer.isEmpty {
                    var lineBytes = buffer[...]
                    if lineBytes.last == carriageReturn { lineBytes = lineBytes.dropLast() }
                    continuation.yield(String(decoding: lineBytes, as: UTF8.self))
                }
                wait(exited)
                waitBriefly(errDone)
                if cancelled.isSet {
                    continuation.finish()
                } else if process.terminationStatus != 0 && process.terminationReason == .exit {
                    continuation.finish(throwing: ProcessFailure(exitCode: process.terminationStatus,
                                                                 stderr: errData.string))
                } else {
                    continuation.finish()
                }
            }

            continuation.onTermination = { _ in
                _ = cancelled.set()
                stop(process)
            }
        }
    }

    public struct Output: Sendable {
        public let exitCode: Int32
        public let stdout: String
        public let stderr: String
        public var combined: String { stdout + "\n" + stderr }
    }

    /// 짧은 명령을 실행해 결과를 한 번에 받는다. 시간 안에 안 끝나면 끝내고 nil.
    public static func capture(executable: URL, arguments: [String], environment: [String: String]? = nil,
                               timeout: TimeInterval = 8) async -> Output? {
        await withCheckedContinuation { (continuation: CheckedContinuation<Output?, Never>) in
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            process.environment = environment ?? childEnvironment()
            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe
            process.standardInput = FileHandle.nullDevice

            let done = watchExit(process)
            do {
                try process.run()
            } catch {
                done.leave()
                continuation.resume(returning: nil)
                return
            }

            // 두 출력을 끝까지 읽고 프로세스도 끝난 뒤에 돌려준다. 하나라도 먼저 돌려주면 마지막 조각을 잃을 수 있다.
            let outData = LockedData()
            let errData = LockedData()
            let answered = LockedFlag()
            drain(outPipe, into: outData, done)
            drain(errPipe, into: errData, done)
            done.notify(queue: .global()) {
                guard answered.set() else { return }
                continuation.resume(returning: Output(exitCode: process.terminationStatus,
                                                      stdout: outData.string, stderr: errData.string))
            }

            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                guard answered.set() else { return }
                stop(process)
                continuation.resume(returning: nil)
            }
        }
    }

    /// 파이프가 닫힐 때까지 따로 읽는다. 읽기가 막혀 있어도 다른 작업을 세우지 않게 스레드를 하나 쓴다.
    private static func drain(_ pipe: Pipe, into data: LockedData, _ group: DispatchGroup) {
        group.enter()
        Thread.detachNewThread {
            if let all = try? pipe.fileHandleForReading.readToEnd() { data.append(all) }
            group.leave()
        }
    }

    /// waitUntilExit는 이미 끝난 프로세스를 영영 기다릴 때가 있어 끝났다는 신호를 직접 받는다. 실행하기 전에 불러야 한다.
    private static func watchExit(_ process: Process) -> DispatchGroup {
        let group = DispatchGroup()
        group.enter()
        process.terminationHandler = { _ in group.leave() }
        return group
    }

    private static func wait(_ group: DispatchGroup) { group.wait() }

    /// 뒤에 남은 자식이 파이프를 붙잡고 있을 수 있어 오래 기다리지는 않는다.
    private static func waitBriefly(_ group: DispatchGroup) { _ = group.wait(timeout: .now() + 2) }
}

/// 처음 세운 쪽만 true를 받는다.
final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return flag }
    func set() -> Bool { lock.lock(); defer { lock.unlock() }; if flag { return false }; flag = true; return true }
}
