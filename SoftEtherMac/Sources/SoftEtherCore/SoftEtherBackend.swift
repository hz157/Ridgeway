import Foundation

public struct SoftEtherAccount: Sendable, Equatable {
    public var name: String
    public var status: String
    public var server: String
    public var hub: String
    public var nic: String

    public init(name: String, status: String, server: String, hub: String, nic: String) {
        self.name = name
        self.status = status
        self.server = server
        self.hub = hub
        self.nic = nic
    }

    public var isConnected: Bool {
        let lower = status.lowercased()
        return lower.contains("online") || lower.contains("connected") || lower.contains("completed")
            || status.contains("已连接") || status.contains("已完成")
    }
}

public enum SoftEtherBackendError: Error, LocalizedError, Sendable {
    case executableMissing
    case serviceNotRunning(detail: String)
    case commandFailed(command: String, exitCode: Int32, output: String)
    case accountCreationFailed(String)
    case nicCreationFailed(String)
    case connectionTimedOut
    case connectionTimedOutWithStatus(String)
    case parseFailure(String)
    case startServiceFailed(String)

    public var errorDescription: String? {
        switch self {
        case .executableMissing:
            return L10n.s(
                "未找到 vpncmd。请安装 SoftEther VPN Client，或在设置中选择 vpncmd 的路径。",
                "vpncmd was not found. Install the SoftEther VPN Client or choose vpncmd in Settings."
            )
        case .serviceNotRunning(let detail):
            return L10n.s(
                "SoftEther VPN Client 服务未运行。请先启动 vpnclient 服务。\n\(detail)",
                "The SoftEther VPN Client service is not running. Start the vpnclient service first.\n\(detail)"
            )
        case .commandFailed(let command, let exitCode, let output):
            let cleaned = Self.cleanOutput(output)
            return L10n.s(
                "命令 \(command) 执行失败（代码 \(exitCode)）。\n\(cleaned)",
                "Command \(command) failed (exit \(exitCode)).\n\(cleaned)"
            )
        case .accountCreationFailed(let detail):
            return L10n.s("创建 VPN 连接配置失败。\n\(detail)", "Could not create the VPN account.\n\(detail)")
        case .nicCreationFailed(let detail):
            return L10n.s(
                "创建虚拟网卡失败。请确认已安装 SoftEther 虚拟网卡驱动。\n\(detail)",
                "Could not create the virtual network adapter. Verify that the SoftEther adapter driver is installed.\n\(detail)"
            )
        case .connectionTimedOut:
            return L10n.s(
                "连接超时。请检查服务器地址、端口、虚拟 Hub、用户名和密码。",
                "The connection timed out. Check the server, port, hub, user name and password."
            )
        case .connectionTimedOutWithStatus(let status):
            return L10n.s(
                "连接超时（当前状态：\(status)）。请检查服务器地址、端口、虚拟 Hub、用户名和密码。",
                "The connection timed out (status: \(status)). Check the server, port, hub, user name and password."
            )
        case .parseFailure(let detail):
            return L10n.s("无法解析 vpncmd 输出。\n\(detail)", "Could not parse vpncmd output.\n\(detail)")
        case .startServiceFailed(let detail):
            return L10n.s("启动 VPN Client 服务失败。\n\(detail)", "Could not start the VPN Client service.\n\(detail)")
        }
    }

    static func cleanOutput(_ output: String) -> String {
        output
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .suffix(8)
            .joined(separator: "\n")
    }
}

public actor SoftEtherBackend {
    public private(set) var settings: AppSettings

    public init(settings: AppSettings = .default) {
        self.settings = settings
    }

    public func update(settings: AppSettings) {
        self.settings = settings
    }

    public func setBackendPath(_ path: String?) {
        settings.backendPath = path
    }

    // MARK: - Discovery

    public static func discoverExecutable(explicitPath: String?) -> URL? {
        let fileManager = FileManager.default
        var candidates: [String] = []
        if let explicitPath, !explicitPath.isEmpty {
            let expanded = (explicitPath as NSString).expandingTildeInPath
            if expanded.hasSuffix("/") {
                candidates.append(expanded + "vpncmd")
            } else {
                candidates.append(expanded)
                candidates.append(expanded + "/vpncmd")
            }
        }
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("backend/vpncmd").path {
            candidates.append(bundled)
        }
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("backend/softether/vpncmd").path {
            candidates.append(bundled)
        }
        if let installed = BundledSoftEther.prepare()?.path {
            candidates.insert(installed, at: 0)
        }
        if let env = ProcessInfo.processInfo.environment["VPNCMD_PATH"], !env.isEmpty {
            candidates.append(env)
        }
        candidates.append(contentsOf: [
            "/usr/local/bin/vpncmd",
            "/usr/local/libexec/softether/vpnclient/vpncmd",
            "/opt/homebrew/bin/vpncmd",
            "/opt/homebrew/libexec/softether/vpnclient/vpncmd",
            "/Library/Application Support/SoftEther VPN Client/vpncmd",
            "/Applications/SoftEther VPN Client.app/Contents/MacOS/vpncmd",
            (NSHomeDirectory() as NSString).appendingPathComponent("softether/vpnclient/vpncmd"),
        ])
        if let path = ProcessInfo.processInfo.environment["PATH"] {
            for directory in path.split(separator: ":") {
                candidates.append(String(directory) + "/vpncmd")
            }
        }

        for candidate in candidates {
            let url = URL(fileURLWithPath: candidate)
            var isDirectory: ObjCBool = false
            if fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory),
                !isDirectory.boolValue,
                fileManager.isExecutableFile(atPath: url.path)
            {
                return url
            }
        }
        return nil
    }

    public static func discoverVpnClient(companionTo vpncmd: URL?) -> URL? {
        var candidates: [String] = []
        if let vpncmd {
            candidates.append(vpncmd.deletingLastPathComponent().appendingPathComponent("vpnclient").path)
            let libexec = vpncmd.deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("vpnclient/vpnclient").path
            candidates.append(libexec)
        }
        candidates.append(contentsOf: [
            "/usr/local/bin/vpnclient",
            "/usr/local/libexec/softether/vpnclient/vpnclient",
            "/opt/homebrew/bin/vpnclient",
            "/opt/homebrew/libexec/softether/vpnclient/vpnclient",
        ])
        for candidate in candidates {
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return URL(fileURLWithPath: candidate)
            }
        }
        return nil
    }

    public func executable() -> URL? {
        Self.discoverExecutable(explicitPath: settings.backendPath)
    }

    public func availability() async -> BackendAvailability {
        guard let executable = executable() else {
            return BackendAvailability(
                state: .executableMissing,
                vpncmdPath: nil,
                vpnclientPath: Self.discoverVpnClient(companionTo: nil)?.path,
                endpoint: settings.serviceEndpoint
            )
        }
        let vpnclient = Self.discoverVpnClient(companionTo: executable)
        do {
            let result = try await run(
                executable: executable,
                arguments: ["/client", settings.serviceEndpoint, "/CSV", "/CMD", "VersionGet"],
                timeout: 10
            )
            if result.exitCode == 0 {
                let version = parseVersion(from: result.stdout) ?? ""
                return BackendAvailability(
                    state: .ready(version: version),
                    vpncmdPath: executable.path,
                    vpnclientPath: vpnclient?.path,
                    endpoint: settings.serviceEndpoint
                )
            }
            if isServiceUnavailable(result.combinedOutput) {
                return BackendAvailability(
                    state: .serviceStopped,
                    vpncmdPath: executable.path,
                    vpnclientPath: vpnclient?.path,
                    endpoint: settings.serviceEndpoint
                )
            }
            return BackendAvailability(
                state: .error(SoftEtherBackendError.cleanOutput(result.combinedOutput)),
                vpncmdPath: executable.path,
                vpnclientPath: vpnclient?.path,
                endpoint: settings.serviceEndpoint
            )
        } catch {
            return BackendAvailability(
                state: .error(error.localizedDescription),
                vpncmdPath: executable.path,
                vpnclientPath: vpnclient?.path,
                endpoint: settings.serviceEndpoint
            )
        }
    }

    public func startService() async throws -> BackendAvailability {
        guard let executable = executable() else { throw SoftEtherBackendError.executableMissing }
        guard let vpnclient = Self.discoverVpnClient(companionTo: executable) else {
            throw SoftEtherBackendError.startServiceFailed(
                L10n.s("未找到 vpnclient 可执行文件。", "The vpnclient executable was not found.")
            )
        }
        let shellPath = shellQuote(vpnclient.path)
        let script = "do shell script \"\(appleScriptEscape("\(shellPath) start"))\" with administrator privileges"
        let osascript = URL(fileURLWithPath: "/usr/bin/osascript")
        let result: ProcessResult
        do {
            result = try await ProcessRunner.run(
                executable: osascript,
                arguments: ["-e", script],
                timeout: 90
            )
        } catch {
            throw SoftEtherBackendError.startServiceFailed(error.localizedDescription)
        }
        guard result.exitCode == 0 else {
            let current = await availability()
            if current.isReady { return current }
            throw SoftEtherBackendError.startServiceFailed(
                SoftEtherBackendError.cleanOutput(result.combinedOutput)
            )
        }
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        return await availability()
    }

    // MARK: - Accounts

    public func listAccounts() async throws -> [SoftEtherAccount] {
        let result = try await runCommand("AccountList", csv: true)
        guard result.exitCode == 0 else { throw commandError("AccountList", result) }
        let rows = CSVParser.parse(result.stdout)
        var accounts: [SoftEtherAccount] = []
        for row in rows where row.count >= 2 {
            let name = row[0].trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            if name == "VPN Connection Setting Name" || name == "VPN 连接设置名称" { continue }
            accounts.append(
                SoftEtherAccount(
                    name: name,
                    status: row.count > 1 ? row[1] : "",
                    server: row.count > 2 ? row[2] : "",
                    hub: row.count > 3 ? row[3] : "",
                    nic: row.count > 4 ? row[4] : ""
                ))
        }
        return accounts
    }

    public func listNICs() async throws -> [String] {
        let result = try await runCommand("NicList", csv: true)
        guard result.exitCode == 0 else { throw commandError("NicList", result) }
        return CSVParser.parse(result.stdout).compactMap { row in
            guard let first = row.first?.trimmingCharacters(in: .whitespaces), !first.isEmpty else {
                return nil
            }
            if first.contains("Virtual Network Adapter") || first.contains("虚拟网络适配器") {
                return nil
            }
            return first
        }
    }

    public func ensureNIC(named name: String) async throws {
        let nics = try await listNICs()
        guard !nics.contains(name) else { return }
        let command = try VPNCmdCommandBuilder.nicCreate(name)
        let result = try await runScript([command], timeout: 45)
        guard result.exitCode == 0 else {
            throw SoftEtherBackendError.nicCreationFailed(SoftEtherBackendError.cleanOutput(result.combinedOutput))
        }
    }

    public func prepareAccount(for profile: VPNProfile, password: String?) async throws -> Bool {
        guard executable() != nil else { throw SoftEtherBackendError.executableMissing }
        try await ensureServiceAvailable()
        try await ensureNIC(named: profile.nicName)

        let accounts = try await listAccounts()
        let exists = accounts.contains(where: { $0.name == profile.accountName })
        if !exists {
            let create = try VPNCmdCommandBuilder.accountCreate(profile)
            let result = try await runScript([create], timeout: 45)
            guard result.exitCode == 0 else {
                throw SoftEtherBackendError.accountCreationFailed(
                    SoftEtherBackendError.cleanOutput(result.combinedOutput)
                )
            }
        }

        let commands = try VPNCmdCommandBuilder.configureCommands(profile: profile, password: password)
        for command in commands {
            // vpncmd continues reading /IN after a failed command, so run each step
            // separately to preserve the real error. The password command alone uses
            // a temp script so the secret never appears in argv.
            let result: ProcessResult
            if command.contains("AccountPasswordSet") {
                result = try await runScript([command], timeout: 30)
            } else {
                result = try await runCommand(command, csv: false, timeout: 30)
            }
            guard result.exitCode == 0 else {
                let name = command.split(separator: " ").first.map(String.init) ?? "AccountSet"
                let output =
                    password.map {
                        result.combinedOutput.replacingOccurrences(of: $0, with: "********")
                    } ?? result.combinedOutput
                throw SoftEtherBackendError.commandFailed(
                    command: name,
                    exitCode: result.exitCode,
                    output: output
                )
            }
        }
        return !exists
    }

    @discardableResult
    public func connect(profile: VPNProfile, password: String?) async throws -> VPNConnectionInfo {
        _ = try await prepareAccount(for: profile, password: password)
        let result = try await runCommand(VPNCmdCommandBuilder.connect(profile), csv: false, timeout: 30)
        guard result.exitCode == 0 else { throw commandError("AccountConnect", result) }
        do {
            return try await waitForConnection(profile: profile, timeout: 35)
        } catch {
            try? await disconnect(profile: profile)
            throw error
        }
    }

    public func disconnect(profile: VPNProfile) async throws {
        let result = try await runCommand(VPNCmdCommandBuilder.disconnect(profile), csv: false, timeout: 30)
        // Disconnecting an already-inactive account is harmless.
        if result.exitCode != 0 && !isInactive(result.combinedOutput) {
            throw commandError("AccountDisconnect", result)
        }
    }

    public func removeAccount(for profile: VPNProfile) async {
        guard executable() != nil else { return }
        let accounts = (try? await listAccounts()) ?? []
        guard accounts.contains(where: { $0.name == profile.accountName }) else { return }
        _ = try? await runCommand(VPNCmdCommandBuilder.delete(profile), csv: false, timeout: 20)
    }

    public func status(for profile: VPNProfile) async throws -> VPNConnectionInfo? {
        let result = try await runCommand(VPNCmdCommandBuilder.statusGet(profile), csv: true, timeout: 20)
        if result.exitCode != 0 {
            if isServiceUnavailable(result.combinedOutput) {
                throw SoftEtherBackendError.serviceNotRunning(
                    detail: SoftEtherBackendError.cleanOutput(result.combinedOutput)
                )
            }
            return nil
        }
        let info = VPNStatusParser.parse(result.stdout)
        return info
    }

    public func waitForConnection(profile: VPNProfile, timeout: TimeInterval) async throws -> VPNConnectionInfo {
        let deadline = Date().addingTimeInterval(timeout)
        var lastInfo: VPNConnectionInfo?
        while Date() < deadline {
            if let info = try await status(for: profile) {
                lastInfo = info
                if Self.isConnected(info) {
                    return info
                }
            }
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }
        if let lastInfo, let status = lastInfo.sessionStatus {
            throw SoftEtherBackendError.connectionTimedOutWithStatus(status)
        }
        throw SoftEtherBackendError.connectionTimedOut
    }

    public static func isConnected(_ info: VPNConnectionInfo) -> Bool {
        if let status = info.sessionStatus?.lowercased(),
            status == "connected" || status.hasPrefix("connected ")
        {
            return true
        }
        let sessionNameKeys = [
            "Session Name", "会话名称", "工作階段名稱", "セッション名",
            "세션 이름", "Nom de la session", "Sitzungsname", "Nombre de la sesión",
            "Имя сеанса",
        ]
        for key in sessionNameKeys {
            if let value = info.raw[key], !value.isEmpty, value != "-" {
                return true
            }
        }
        guard let status = info.sessionStatus?.lowercased() else { return false }
        return status.contains("completed") || status.contains("established")
            || status.contains("已建立") || status.contains("已完成")
    }

    /// Updates only the password cached by the VPN Client service.
    public func updateStoredPassword(for profile: VPNProfile, password: String) async throws {
        try VPNCmdCommandBuilder.validateForScript(password, field: "password")
        let command =
            "AccountPasswordSet \(VPNCmdCommandBuilder.quoted(profile.accountName)) "
            + "/PASSWORD:\(VPNCmdCommandBuilder.quoted(password)) /TYPE:standard"
        let result = try await runScript([command], timeout: 30)
        guard result.exitCode == 0 else {
            let output = result.combinedOutput.replacingOccurrences(of: password, with: "********")
            throw SoftEtherBackendError.commandFailed(
                command: "AccountPasswordSet",
                exitCode: result.exitCode,
                output: output
            )
        }
    }

    // MARK: - Execution

    private func ensureServiceAvailable() async throws {
        guard executable() != nil else { throw SoftEtherBackendError.executableMissing }
        let result = try await run(
            executable: executable()!,
            arguments: ["/client", settings.serviceEndpoint, "/CSV", "/CMD", "VersionGet"],
            timeout: 10
        )
        if result.exitCode != 0 {
            if isServiceUnavailable(result.combinedOutput) {
                throw SoftEtherBackendError.serviceNotRunning(
                    detail: SoftEtherBackendError.cleanOutput(result.combinedOutput)
                )
            }
            throw SoftEtherBackendError.commandFailed(
                command: "VersionGet",
                exitCode: result.exitCode,
                output: result.combinedOutput
            )
        }
    }

    private func runCommand(_ command: String, csv: Bool, timeout: TimeInterval = 30) async throws -> ProcessResult {
        guard let executable = executable() else { throw SoftEtherBackendError.executableMissing }
        var arguments = ["/client", settings.serviceEndpoint]
        if csv { arguments.append("/CSV") }
        arguments.append(contentsOf: ["/CMD", command])
        return try await run(executable: executable, arguments: arguments, timeout: timeout)
    }

    private func runScript(_ commands: [String], timeout: TimeInterval) async throws -> ProcessResult {
        guard let executable = executable() else { throw SoftEtherBackendError.executableMissing }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SoftEtherMac-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        defer { try? FileManager.default.removeItem(at: directory) }

        let scriptURL = directory.appendingPathComponent("commands.txt")
        let script = commands.joined(separator: "\n") + "\nexit\n"
        guard let data = script.data(using: .utf8) else {
            throw SoftEtherBackendError.parseFailure("Unable to encode vpncmd script")
        }
        try data.write(to: scriptURL, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: scriptURL.path)

        return try await run(
            executable: executable,
            arguments: ["/client", settings.serviceEndpoint, "/IN:\(scriptURL.path)"],
            timeout: timeout
        )
    }

    private func run(executable: URL, arguments: [String], timeout: TimeInterval) async throws -> ProcessResult {
        try await ProcessRunner.run(executable: executable, arguments: arguments, timeout: timeout)
    }

    private func commandError(_ command: String, _ result: ProcessResult) -> SoftEtherBackendError {
        if isServiceUnavailable(result.combinedOutput) {
            return .serviceNotRunning(detail: SoftEtherBackendError.cleanOutput(result.combinedOutput))
        }
        return .commandFailed(
            command: command,
            exitCode: result.exitCode,
            output: result.combinedOutput
        )
    }

    private func isServiceUnavailable(_ output: String) -> Bool {
        let lower = output.lowercased()
        return lower.contains("unable to connect to the vpn client service")
            || lower.contains("vpn client service has started")
            || lower.contains("connection refused")
            || lower.contains("could not connect to")
            || output.contains("无法连接")
            || output.contains("VPN Client 服务")
    }

    private func isInactive(_ output: String) -> Bool {
        let lower = output.lowercased()
        return lower.contains("offline") || lower.contains("not connected")
            || lower.contains("account is offline") || output.contains("离线")
    }

    private func parseVersion(from csv: String) -> String? {
        let values = CSVParser.twoColumnDictionary(csv)
        for key in ["Version Information", "版本信息", "Version"] {
            if let value = values[key], !value.isEmpty { return value }
        }
        return nil
    }

    private func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func appleScriptEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
