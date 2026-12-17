import Foundation
import Network
import Security

public struct ServerCertificateInfo: Equatable, Sendable {
    public var fingerprintSHA256: String
    public var subject: String
    public var host: String
    public var port: UInt16

    public init(fingerprintSHA256: String, subject: String, host: String, port: UInt16) {
        self.fingerprintSHA256 = fingerprintSHA256
        self.subject = subject
        self.host = host
        self.port = port
    }

    public var formattedFingerprint: String {
        stride(from: 0, to: fingerprintSHA256.count, by: 2).map { index in
            let start = fingerprintSHA256.index(fingerprintSHA256.startIndex, offsetBy: index)
            let end =
                fingerprintSHA256.index(start, offsetBy: 2, limitedBy: fingerprintSHA256.endIndex)
                ?? fingerprintSHA256.endIndex
            return String(fingerprintSHA256[start..<end]).uppercased()
        }.joined(separator: ":")
    }
}

public enum PasswordChangeError: Error, LocalizedError, Sendable {
    case invalidInput(String)
    case certificateNotTrusted(ServerCertificateInfo)
    case certificateMismatch(expected: String, actual: ServerCertificateInfo)
    case tlsFailed(String)
    case disconnected
    case httpError(status: Int, body: String)
    case protocolError(String)
    case serverError(code: UInt32, message: String)
    case oldPasswordWrong
    case passwordChangeDenied
    case hubNotFound
    case notPasswordAuth
    case timeout

    public var errorDescription: String? {
        switch self {
        case .invalidInput(let message):
            return message
        case .certificateNotTrusted(let info):
            return L10n.s(
                "尚未信任服务器证书（SHA-256：\(info.formattedFingerprint)）。请先确认指纹。",
                "The server certificate is not trusted yet (SHA-256: \(info.formattedFingerprint)). Verify its fingerprint first."
            )
        case .certificateMismatch(let expected, let actual):
            return L10n.s(
                "服务器证书与已保存的指纹不一致。\n已保存：\(expected)\n当前：\(actual.fingerprintSHA256)\n可能存在中间人攻击，已中止。",
                "The server certificate does not match the pinned fingerprint.\nPinned: \(expected)\nCurrent: \(actual.fingerprintSHA256)\nPossible man-in-the-middle attack; aborted."
            )
        case .tlsFailed(let message):
            return L10n.s("TLS 连接失败：\(message)", "TLS connection failed: \(message)")
        case .disconnected:
            return L10n.s("服务器意外断开连接。", "The server closed the connection unexpectedly.")
        case .httpError(let status, let body):
            return L10n.s("服务器返回 HTTP \(status)。\n\(body)", "The server returned HTTP \(status).\n\(body)")
        case .protocolError(let message):
            return L10n.s("SoftEther 协议错误：\(message)", "SoftEther protocol error: \(message)")
        case .serverError(let code, let message):
            return L10n.s("服务器返回错误 \(code)：\(message)", "The server returned error \(code): \(message)")
        case .oldPasswordWrong:
            return L10n.s(
                "旧密码不正确，或该用户不存在。",
                "The old password is incorrect, or the user does not exist."
            )
        case .passwordChangeDenied:
            return L10n.s(
                "服务器管理员禁止用户修改密码，或用户策略不允许修改。",
                "The server administrator or the user policy does not allow password changes."
            )
        case .hubNotFound:
            return L10n.s("虚拟 Hub 不存在。", "The virtual hub does not exist.")
        case .notPasswordAuth:
            return L10n.s(
                "该用户不是密码认证用户，无法修改密码。",
                "This user does not use password authentication.")
        case .timeout:
            return L10n.s("连接服务器超时。", "Connecting to the server timed out.")
        }
    }
}

/// Implements the SoftEther "password change" RPC directly (the same protocol used by
/// the Windows VPN Client Manager), so a normal user can rotate a password without
/// administrator rights.
public actor SoftEtherPasswordService {
    public init() {}

    public func probeCertificate(host: String, port: UInt16) async throws -> ServerCertificateInfo {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, port != 0 else {
            throw PasswordChangeError.invalidInput(
                L10n.s("请填写服务器地址和端口。", "Enter a server address and port.")
            )
        }
        let connection = try TLSClient(host: trimmed, port: port)
        do {
            try await withTimeout(seconds: 15) {
                try await connection.connect()
            }
            guard let info = connection.certificateInfo else {
                throw PasswordChangeError.tlsFailed(
                    L10n.s("未能读取服务器证书。", "The server certificate could not be read.")
                )
            }
            connection.close()
            return info
        } catch {
            connection.close()
            throw normalize(error)
        }
    }

    @discardableResult
    public func changePassword(
        host: String,
        port: UInt16,
        hub: String,
        username: String,
        oldPassword: String,
        newPassword: String,
        expectedCertificateSHA256: String?
    ) async throws -> ServerCertificateInfo {
        let host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let hub = hub.trimmingCharacters(in: .whitespacesAndNewlines)
        let username = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, port != 0 else {
            throw PasswordChangeError.invalidInput(
                L10n.s("请填写服务器地址和端口。", "Enter a server address and port.")
            )
        }
        guard !hub.isEmpty else {
            throw PasswordChangeError.invalidInput(L10n.s("请填写虚拟 Hub。", "Enter a virtual hub."))
        }
        guard !username.isEmpty else {
            throw PasswordChangeError.invalidInput(L10n.s("请填写用户名。", "Enter a user name."))
        }
        guard !oldPassword.isEmpty else {
            throw PasswordChangeError.invalidInput(L10n.s("请输入旧密码。", "Enter the old password."))
        }
        guard !newPassword.isEmpty, newPassword.utf8.count <= 255 else {
            throw PasswordChangeError.invalidInput(
                L10n.s("新密码不能为空，且不能超过 255 字节。", "The new password must be 1-255 bytes.")
            )
        }
        guard oldPassword.utf8.count <= 255 else {
            throw PasswordChangeError.invalidInput(
                L10n.s("旧密码长度异常。", "The old password is too long.")
            )
        }

        let connection = try TLSClient(host: host, port: port)
        do {
            let info = try await withTimeout(seconds: 30) { () -> ServerCertificateInfo in
                try await connection.connect()
                guard let info = connection.certificateInfo else {
                    throw PasswordChangeError.tlsFailed(
                        L10n.s("未能读取服务器证书。", "The server certificate could not be read.")
                    )
                }
                if let expectedCertificateSHA256, !expectedCertificateSHA256.isEmpty {
                    let expected =
                        expectedCertificateSHA256
                        .lowercased()
                        .replacingOccurrences(of: ":", with: "")
                        .replacingOccurrences(of: " ", with: "")
                    guard expected == info.fingerprintSHA256 else {
                        throw PasswordChangeError.certificateMismatch(
                            expected: expectedCertificateSHA256,
                            actual: info
                        )
                    }
                } else {
                    // Do not transmit the password until the user has pinned the certificate.
                    throw PasswordChangeError.certificateNotTrusted(info)
                }

                try await connection.sendSignature()
                let hello = try await connection.readPackResponse()
                guard let random = hello.data("random"), random.count == 20 else {
                    throw PasswordChangeError.protocolError(
                        L10n.s("服务器 Hello 数据缺少随机数。", "The server hello packet has no random value.")
                    )
                }

                let hashedOld = SoftEtherCrypto.hashedPassword(username: username, password: oldPassword)
                let secureOld = SoftEtherCrypto.securePassword(hashedPassword: hashedOld, random: random)
                let hashedNew = SoftEtherCrypto.hashedPassword(username: username, password: newPassword)
                let ntlmNew = SoftEtherCrypto.ntPasswordHash(password: newPassword)

                var pack = Pack()
                pack.addString("client_str", "SoftEther VPN Client")
                pack.addInt("client_ver", 502)
                pack.addInt("client_build", 5192)
                pack.addString("method", "password")
                pack.addString("hubname", hub)
                pack.addString("username", username)
                pack.addData("secure_old_password", secureOld)
                pack.addData("new_password", hashedNew)
                pack.addData("new_password_ntlm", ntlmNew)
                let dummyCount = Int.random(in: 0..<1000)
                if dummyCount > 0 {
                    pack.addData("pencore", SoftEtherCrypto.randomBytes(dummyCount))
                }

                try await connection.sendChangePassword(pack: pack)
                let response = try await connection.readPackResponse()
                let errorCode = response.int("error") ?? 0
                if errorCode != 0 {
                    throw Self.mapServerError(errorCode)
                }
                return info
            }
            connection.close()
            return info
        } catch {
            connection.close()
            throw normalize(error)
        }
    }

    private func normalize(_ error: Error) -> Error {
        if error is PasswordChangeError { return error }
        if error is CancellationError {
            return PasswordChangeError.timeout
        }
        if let urlError = error as? NWError {
            return PasswordChangeError.tlsFailed(urlError.localizedDescription)
        }
        if error is TimeoutError {
            return PasswordChangeError.timeout
        }
        return PasswordChangeError.tlsFailed(error.localizedDescription)
    }

    private static func mapServerError(_ code: UInt32) -> PasswordChangeError {
        switch code {
        case 69:
            return .oldPasswordWrong
        case 52, 12:
            return .passwordChangeDenied
        case 8:
            return .hubNotFound
        case 68:
            return .notPasswordAuth
        default:
            let messages: [UInt32: String] = [
                1: L10n.s("无法连接到服务器。", "Could not connect to the server."),
                4: L10n.s("协议错误。", "Protocol error."),
                5: L10n.s("服务器拒绝了连接。", "The server refused the connection."),
                37: L10n.s("连接尚未建立。", "The connection is not established."),
            ]
            return .serverError(
                code: code,
                message: messages[code] ?? L10n.s("未知错误。", "Unknown error.")
            )
        }
    }
}

// MARK: - TLS / HTTP transport

private final class TLSClient: @unchecked Sendable {
    private let host: String
    private let port: UInt16
    private let queue = DispatchQueue(label: "SoftEtherMac.password-rpc")
    private let capture = CertificateCapture()
    private var connection: NWConnection!
    private var buffer = Data()
    private var readyContinuation: CheckedContinuation<Void, Error>?
    private var readyResumed = false
    private let stateLock = NSLock()

    init(host: String, port: UInt16) throws {
        self.host = host
        self.port = port

        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_tls_server_name(tls.securityProtocolOptions, host)
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        sec_protocol_options_set_tls_resumption_enabled(tls.securityProtocolOptions, false)
        let capture = self.capture
        sec_protocol_options_set_verify_block(
            tls.securityProtocolOptions,
            { metadata, trust, complete in
                let secTrust = sec_trust_copy_ref(trust).takeRetainedValue()
                capture.capture(metadata: metadata, trust: secTrust, host: host, port: port)
                complete(true)
            }, queue)

        let parameters = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        parameters.allowLocalEndpointReuse = true
        self.connection = NWConnection(
            host: NWEndpoint.Host(host),
            port: NWEndpoint.Port(rawValue: port) ?? .https,
            using: parameters
        )
    }

    var certificateInfo: ServerCertificateInfo? {
        capture.info
    }

    func connect() async throws {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.resumeReady(.success(()))
            case .failed(let error):
                self.resumeReady(.failure(PasswordChangeError.tlsFailed(error.localizedDescription)))
            case .cancelled:
                self.resumeReady(.failure(CancellationError()))
            case .waiting(let error):
                // Keep waiting for a short while; NWConnection will fail on a real error.
                _ = error
            default:
                break
            }
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.stateLock.lock()
                self.readyContinuation = continuation
                self.stateLock.unlock()
                self.connection.start(queue: self.queue)
            }
        } onCancel: {
            self.close()
        }
    }

    private func resumeReady(_ result: Result<Void, Error>) {
        stateLock.lock()
        guard !readyResumed, let continuation = readyContinuation else {
            stateLock.unlock()
            return
        }
        readyResumed = true
        readyContinuation = nil
        stateLock.unlock()
        continuation.resume(with: result)
    }

    func close() {
        connection.stateUpdateHandler = nil
        connection.cancel()
        resumeReady(.failure(CancellationError()))
    }

    func sendSignature() async throws {
        let body = Data("VPNCONNECT".utf8)
        var request = Data()
        request.append("POST /vpnsvc/connect.cgi HTTP/1.1\r\n".data(using: .utf8)!)
        request.append("Host: \(host)\r\n".data(using: .utf8)!)
        request.append("Content-Type: application/octet-stream\r\n".data(using: .utf8)!)
        request.append("Connection: Keep-Alive\r\n".data(using: .utf8)!)
        request.append("Content-Length: \(body.count)\r\n\r\n".data(using: .utf8)!)
        request.append(body)
        try await send(request)
    }

    func sendChangePassword(pack: Pack) async throws {
        let body = pack.encoded
        var request = Data()
        request.append("POST /vpnsvc/vpn.cgi HTTP/1.1\r\n".data(using: .utf8)!)
        request.append("Host: \(host)\r\n".data(using: .utf8)!)
        request.append("Content-Type: application/octet-stream\r\n".data(using: .utf8)!)
        request.append("Connection: Keep-Alive\r\n".data(using: .utf8)!)
        request.append("Content-Length: \(body.count)\r\n\r\n".data(using: .utf8)!)
        request.append(body)
        try await send(request)
    }

    func readPackResponse() async throws -> Pack {
        let headerData = try await read(until: Data("\r\n\r\n".utf8), limit: 64 * 1024)
        guard headerData.count >= 4 else { throw PasswordChangeError.disconnected }
        let headerBytes = headerData.dropLast(4)
        guard let headerText = String(data: Data(headerBytes), encoding: .utf8) else {
            throw PasswordChangeError.protocolError(
                L10n.s("HTTP 响应头不是 UTF-8。", "The HTTP response header is not UTF-8.")
            )
        }
        var lines = headerText.components(separatedBy: "\r\n")
        guard let statusLine = lines.first else { throw PasswordChangeError.disconnected }
        lines.removeFirst()
        let statusParts = statusLine.split(separator: " ", maxSplits: 2).map(String.init)
        guard statusParts.count >= 2, let status = Int(statusParts[1]) else {
            throw PasswordChangeError.protocolError(
                L10n.s("无法解析 HTTP 状态行。", "Could not parse the HTTP status line.")
            )
        }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            headers[key] = value
        }

        let length = Int(headers["content-length"] ?? "") ?? 0
        guard length > 0, length <= 16 * 1024 * 1024 else {
            throw PasswordChangeError.httpError(status: status, body: "")
        }
        let body = try await read(exactly: length)
        guard status == 200 else {
            let text = String(data: body, encoding: .utf8) ?? ""
            throw PasswordChangeError.httpError(status: status, body: text)
        }
        do {
            return try Pack.decode(body)
        } catch {
            throw PasswordChangeError.protocolError(error.localizedDescription)
        }
    }

    private func send(_ data: Data) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                connection.send(
                    content: data,
                    completion: .contentProcessed { error in
                        if let error {
                            continuation.resume(throwing: PasswordChangeError.tlsFailed(error.localizedDescription))
                        } else {
                            continuation.resume()
                        }
                    })
            }
        } onCancel: {
            close()
        }
    }

    private func read(until marker: Data, limit: Int) async throws -> Data {
        while true {
            if let range = buffer.range(of: marker) {
                let end = range.upperBound
                let result = Data(buffer[buffer.startIndex..<end])
                buffer.removeSubrange(buffer.startIndex..<end)
                return result
            }
            if buffer.count > limit {
                throw PasswordChangeError.protocolError(
                    L10n.s("HTTP 响应头过大。", "The HTTP response header is too large.")
                )
            }
            let chunk = try await receiveSome()
            buffer.append(chunk)
        }
    }

    private func read(exactly count: Int) async throws -> Data {
        while buffer.count < count {
            let chunk = try await receiveSome()
            buffer.append(chunk)
        }
        let result = Data(buffer.prefix(count))
        buffer.removeFirst(count)
        return result
    }

    private func receiveSome() async throws -> Data {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
                connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, isComplete, error in
                    if let error {
                        continuation.resume(throwing: PasswordChangeError.tlsFailed(error.localizedDescription))
                    } else if let data, !data.isEmpty {
                        continuation.resume(returning: data)
                    } else if isComplete {
                        continuation.resume(throwing: PasswordChangeError.disconnected)
                    } else {
                        continuation.resume(throwing: PasswordChangeError.disconnected)
                    }
                }
            }
        } onCancel: {
            close()
        }
    }
}

private final class CertificateCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: ServerCertificateInfo?

    var info: ServerCertificateInfo? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func capture(metadata: sec_protocol_metadata_t, trust: SecTrust, host: String, port: UInt16) {
        var leaf: SecCertificate?
        sec_protocol_metadata_access_peer_certificate_chain(metadata) { certificate in
            if leaf == nil {
                leaf = sec_certificate_copy_ref(certificate).takeRetainedValue()
            }
        }
        let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate]
        if leaf == nil { leaf = chain?.first }
        if leaf == nil, SecTrustGetCertificateCount(trust) > 0 {
            leaf = SecTrustGetCertificateAtIndex(trust, 0)
        }
        guard let leaf else {
            return
        }
        let der = SecCertificateCopyData(leaf) as Data
        let fingerprint = SoftEtherCrypto.sha256Hex(der)
        let subject = SecCertificateCopySubjectSummary(leaf) as String? ?? ""
        let info = ServerCertificateInfo(
            fingerprintSHA256: fingerprint,
            subject: subject,
            host: host,
            port: port
        )
        lock.lock()
        stored = info
        lock.unlock()
    }
}

private struct TimeoutError: Error {}

private func withTimeout<T>(seconds: Double, operation: @escaping () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            try await operation()
        }
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            throw TimeoutError()
        }
        guard let result = try await group.next() else {
            throw TimeoutError()
        }
        group.cancelAll()
        return result
    }
}
