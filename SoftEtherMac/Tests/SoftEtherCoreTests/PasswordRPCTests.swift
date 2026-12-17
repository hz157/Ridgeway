import Foundation
import Testing

@testable import SoftEtherCore

struct PasswordRPCTests {
    @Test func passwordChangeHandshakeAndErrorMapping() async throws {
        let fixtureDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SoftEtherRPCTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: fixtureDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fixtureDirectory) }

        let certificate = fixtureDirectory.appendingPathComponent("cert.pem")
        let key = fixtureDirectory.appendingPathComponent("key.pem")
        try generateCertificate(certificate: certificate, key: key)

        let script = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // SoftEtherCoreTests
            .deletingLastPathComponent()  // Tests
            .appendingPathComponent("MockSoftEtherServer.py")
        #expect(FileManager.default.fileExists(atPath: script.path))

        let server = Process()
        server.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        server.arguments = [script.path, certificate.path, key.path]
        let output = Pipe()
        server.standardOutput = output
        server.standardError = Pipe()
        try server.run()
        defer {
            if server.isRunning { server.terminate() }
        }

        let port = try readPort(from: output.fileHandleForReading)
        let service = SoftEtherPasswordService()

        let info = try await service.probeCertificate(host: "127.0.0.1", port: port)
        #expect(info.fingerprintSHA256.count == 64)

        do {
            _ = try await service.changePassword(
                host: "127.0.0.1",
                port: port,
                hub: "VPN",
                username: "alice",
                oldPassword: "old-secret",
                newPassword: "new-secret",
                expectedCertificateSHA256: nil
            )
            Issue.record("Expected certificateNotTrusted")
        } catch let error as PasswordChangeError {
            guard case .certificateNotTrusted(let captured) = error else {
                Issue.record("Unexpected error: \(error)")
                return
            }
            #expect(captured.fingerprintSHA256 == info.fingerprintSHA256)
        }
    }

    @Test func successfulPasswordChange() async throws {
        let fixtureDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SoftEtherRPCTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: fixtureDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fixtureDirectory) }
        let certificate = fixtureDirectory.appendingPathComponent("cert.pem")
        let key = fixtureDirectory.appendingPathComponent("key.pem")
        try generateCertificate(certificate: certificate, key: key)

        let script = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MockSoftEtherServer.py")

        let server = Process()
        server.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        server.arguments = [script.path, certificate.path, key.path]
        let output = Pipe()
        server.standardOutput = output
        server.standardError = Pipe()
        try server.run()
        defer { if server.isRunning { server.terminate() } }
        let port = try readPort(from: output.fileHandleForReading)

        let service = SoftEtherPasswordService()
        let info = try await service.probeCertificate(host: "127.0.0.1", port: port)
        let result = try await service.changePassword(
            host: "127.0.0.1",
            port: port,
            hub: "VPN",
            username: "alice",
            oldPassword: "old-secret",
            newPassword: "new-secret",
            expectedCertificateSHA256: info.fingerprintSHA256
        )
        #expect(result.fingerprintSHA256 == info.fingerprintSHA256)
    }

    private func generateCertificate(certificate: URL, key: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        process.arguments = [
            "req", "-x509", "-newkey", "rsa:2048", "-nodes",
            "-keyout", key.path, "-out", certificate.path,
            "-days", "2", "-subj", "/CN=127.0.0.1",
        ]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }

    private func readPort(from handle: FileHandle) throws -> UInt16 {
        var data = Data()
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            let chunk = handle.availableData
            if chunk.isEmpty {
                Thread.sleep(forTimeInterval: 0.05)
                continue
            }
            data.append(chunk)
            if let text = String(data: data, encoding: .utf8),
                let line = text.split(separator: "\n").first(where: { $0.hasPrefix("PORT=") }),
                let port = UInt16(line.dropFirst(5).trimmingCharacters(in: .whitespaces))
            {
                return port
            }
        }
        throw PasswordChangeError.timeout
    }
}
