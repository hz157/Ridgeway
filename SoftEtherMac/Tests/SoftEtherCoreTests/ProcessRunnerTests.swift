import Foundation
import Testing

@testable import SoftEtherCore

struct ProcessRunnerTests {
    @Test func capturesStdoutStderrAndExitCode() async throws {
        let script = FileManager.default.temporaryDirectory
            .appendingPathComponent("softether-test-\(UUID().uuidString).sh")
        let contents = """
            #!/bin/sh
            echo "hello $1"
            echo "problem" >&2
            exit 7
            """
        try contents.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        defer { try? FileManager.default.removeItem(at: script) }

        let result = try await ProcessRunner.run(executable: script, arguments: ["world"], timeout: 10)
        #expect(result.exitCode == 7)
        #expect(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "hello world")
        #expect(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines) == "problem")
        #expect(!result.timedOut)
    }

    @Test func timeoutTerminatesProcess() async throws {
        let script = FileManager.default.temporaryDirectory
            .appendingPathComponent("softether-timeout-\(UUID().uuidString).sh")
        try "#!/bin/sh\nsleep 10\n".write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        defer { try? FileManager.default.removeItem(at: script) }

        let result = try await ProcessRunner.run(executable: script, arguments: [], timeout: 0.5)
        #expect(result.timedOut)
    }
}
