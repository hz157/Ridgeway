import Darwin
import Foundation

public struct ProcessResult: Sendable {
    public var exitCode: Int32
    public var stdout: String
    public var stderr: String
    public var timedOut: Bool

    public init(exitCode: Int32, stdout: String, stderr: String, timedOut: Bool) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.timedOut = timedOut
    }

    public var combinedOutput: String {
        [stdout, stderr].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

public enum ProcessRunnerError: Error, LocalizedError, Sendable {
    case launchFailed(String)
    case timeout

    public var errorDescription: String? {
        switch self {
        case .launchFailed(let message):
            return L10n.s("无法启动 vpncmd：\(message)", "Could not launch vpncmd: \(message)")
        case .timeout:
            return L10n.s("vpncmd 命令执行超时。", "The vpncmd command timed out.")
        }
    }
}

public enum ProcessRunner {
    public static func run(
        executable: URL,
        arguments: [String],
        environment: [String: String]? = nil,
        timeout: TimeInterval = 30
    ) async throws -> ProcessResult {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments

        var env = environment ?? ProcessInfo.processInfo.environment
        env["LC_ALL"] = env["LC_ALL"] ?? "en_US.UTF-8"
        env["LANG"] = env["LANG"] ?? "en_US.UTF-8"
        let defaultPath = "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        if let path = env["PATH"], !path.isEmpty {
            env["PATH"] = path + ":" + defaultPath
        } else {
            env["PATH"] = defaultPath
        }
        process.environment = env

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.standardInput = FileHandle.nullDevice

        let stdoutCollector = OutputCollector(stdoutPipe.fileHandleForReading)
        let stderrCollector = OutputCollector(stderrPipe.fileHandleForReading)
        let state = RunState()

        return try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { process in
                let stdoutData = stdoutCollector.finish()
                let stderrData = stderrCollector.finish()
                let result = ProcessResult(
                    exitCode: process.terminationStatus,
                    stdout: String(decoding: stdoutData, as: UTF8.self),
                    stderr: String(decoding: stderrData, as: UTF8.self),
                    timedOut: state.timedOut
                )
                if state.finish() {
                    continuation.resume(returning: result)
                }
            }

            do {
                try process.run()
            } catch {
                _ = state.finish()
                continuation.resume(throwing: ProcessRunnerError.launchFailed(error.localizedDescription))
                return
            }

            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
                guard process.isRunning else { return }
                state.markTimedOut()
                process.terminate()
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2) {
                    if process.isRunning {
                        kill(process.processIdentifier, SIGKILL)
                    }
                }
            }
        }
    }
}

private final class RunState: @unchecked Sendable {
    private let lock = NSLock()
    private var finished = false
    private var didTimeOut = false

    var timedOut: Bool {
        lock.lock()
        defer { lock.unlock() }
        return didTimeOut
    }

    func markTimedOut() {
        lock.lock()
        didTimeOut = true
        lock.unlock()
    }

    func finish() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if finished { return false }
        finished = true
        return true
    }
}

private final class OutputCollector: @unchecked Sendable {
    private let handle: FileHandle
    private let lock = NSLock()
    private var data = Data()
    private var finished = false

    init(_ handle: FileHandle) {
        self.handle = handle
        handle.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard let self, !chunk.isEmpty else { return }
            self.lock.lock()
            self.data.append(chunk)
            self.lock.unlock()
        }
    }

    func finish() -> Data {
        lock.lock()
        if finished {
            let result = data
            lock.unlock()
            return result
        }
        finished = true
        lock.unlock()

        handle.readabilityHandler = nil
        if let remainder = try? handle.readToEnd() {
            lock.lock()
            data.append(remainder)
            lock.unlock()
        }
        try? handle.close()

        lock.lock()
        defer { lock.unlock() }
        return data
    }
}
