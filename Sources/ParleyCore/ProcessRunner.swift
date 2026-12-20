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
        return trimmed.isEmpty ? "프로세스가 코드 \(exitCode)로 끝났습니다" : trimmed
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
    static func stop(_ process: Process) {
        guard process.isRunning else { return }
        let pid = process.processIdentifier
        process.terminate()
        #if !os(Windows)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
            if process.isRunning { kill(pid, SIGKILL) }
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

            let errData = LockedData()
            errPipe.fileHandleForReading.readabilityHandler = { handle in
                let chunk = handle.availableData
                if !chunk.isEmpty { errData.append(chunk) }
            }

            do {
                try process.run()
            } catch {
                continuation.finish(throwing: error)
                return
            }

            if let stdin, let data = stdin.data(using: .utf8) {
                try? inPipe.fileHandleForWriting.write(contentsOf: data)
            }
            try? inPipe.fileHandleForWriting.close()

            let reader = Task.detached {
                do {
                    // FileHandle.bytes 는 애플 플랫폼에만 있어서 직접 읽고 줄로 나눈다.
                    var buffer = Data()
                    while true {
                        let chunk = try outPipe.fileHandleForReading.read(upToCount: 64 * 1024) ?? Data()
                        if chunk.isEmpty { break }
                        buffer.append(chunk)
                        while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                            var line = buffer[buffer.startIndex..<newline]
                            if line.last == UInt8(ascii: "\r") { line = line.dropLast() }
                            continuation.yield(String(decoding: line, as: UTF8.self))
                            buffer.removeSubrange(buffer.startIndex...newline)
                        }
                    }
                    if !buffer.isEmpty {
                        if buffer.last == UInt8(ascii: "\r") { buffer.removeLast() }
                        continuation.yield(String(decoding: buffer, as: UTF8.self))
                    }
                    process.waitUntilExit()
                    errPipe.fileHandleForReading.readabilityHandler = nil
                    if process.terminationStatus != 0 && process.terminationReason == .exit {
                        continuation.finish(throwing: ProcessFailure(exitCode: process.terminationStatus,
                                                                     stderr: errData.string))
                    } else {
                        continuation.finish()
                    }
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                reader.cancel()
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

            let outData = LockedData()
            let errData = LockedData()
            outPipe.fileHandleForReading.readabilityHandler = { h in
                let c = h.availableData
                if !c.isEmpty { outData.append(c) }
            }
            errPipe.fileHandleForReading.readabilityHandler = { h in
                let c = h.availableData
                if !c.isEmpty { errData.append(c) }
            }

            let timedOut = LockedFlag()
            process.terminationHandler = { p in
                outPipe.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil
                // 남은 출력을 마저 읽는다.
                if let rest = try? outPipe.fileHandleForReading.readToEnd() { outData.append(rest) }
                if let rest = try? errPipe.fileHandleForReading.readToEnd() { errData.append(rest) }
                if timedOut.value {
                    continuation.resume(returning: nil)
                } else {
                    continuation.resume(returning: Output(exitCode: p.terminationStatus,
                                                          stdout: outData.string, stderr: errData.string))
                }
            }

            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(returning: nil)
                return
            }

            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if process.isRunning {
                    timedOut.set()
                    stop(process)
                }
            }
        }
    }
}

final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    var value: Bool { lock.lock(); defer { lock.unlock() }; return flag }
    func set() { lock.lock(); flag = true; lock.unlock() }
}
