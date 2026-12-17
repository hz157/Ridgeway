import CryptoKit
import Foundation

public enum SeconBackendError: Error, LocalizedError, Sendable {
    case executableMissing
    case daemonStartFailed(String)
    case daemonUnavailable(String)
    case connectFailed(String)
    case commandFailed(String)

    public var errorDescription: String? {
        switch self {
        case .executableMissing:
            return L10n.s("未找到内置连接引擎。", "The built-in connection engine was not found.")
        case .daemonStartFailed(let detail):
            return L10n.s("无法启动内置连接服务。\n\(detail)", "Could not start the built-in connection service.\n\(detail)")
        case .daemonUnavailable(let detail):
            return L10n.s("内置连接服务不可用。\n\(detail)", "The built-in connection service is unavailable.\n\(detail)")
        case .connectFailed(let detail):
            return L10n.s("连接失败。\n\(detail)", "Connection failed.\n\(detail)")
        case .commandFailed(let detail):
            return L10n.s("连接引擎命令失败。\n\(detail)", "The connection engine command failed.\n\(detail)")
        }
    }
}

/// Native arm64 SoftEther-compatible engine. It uses `utun` + a userspace L2/DHCP
/// implementation, so it does not need the legacy TAP kernel extension.
public actor SeconBackend {
    public let executable: URL
    public let directory: URL
    public let configURL: URL
    public let socketURL: URL
    public let logURL: URL
    /// Read-only source of truth for the privileged service binary (the signed
    /// app bundle when available). Never take the install source from a
    /// user-writable directory.
    private let serviceSource: URL

    private var profiles: [VPNProfile] = []
    private var passwords: [UUID: String] = [:]
    private var cachedVersion = ""
    private var versionMarkerURL: URL {
        directory.appendingPathComponent("daemon.version")
    }

    public init?() {
        guard let discovered = Self.discoverExecutable() else { return nil }
        let base: URL
        if let override = ProcessInfo.processInfo.environment["SOFTETHERMAC_SUPPORT_DIR"], !override.isEmpty {
            base = URL(fileURLWithPath: (override as NSString).expandingTildeInPath, isDirectory: true)
        } else {
            let support =
                FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
            base = support.appendingPathComponent("SoftEtherMac", isDirectory: true)
        }
        let directory =
            base
            .appendingPathComponent("secon", isDirectory: true)
        self.directory = directory
        self.configURL = directory.appendingPathComponent("config.toml")
        self.socketURL = directory.appendingPathComponent("secon.sock")
        self.logURL = directory.appendingPathComponent("daemon.log")
        self.serviceSource = discovered
        self.executable = Self.installIfNeeded(discovered, into: directory)
    }

    private static func installIfNeeded(_ source: URL, into directory: URL) -> URL {
        guard source.path.hasPrefix(Bundle.main.bundlePath) else { return source }
        let destination = directory.appendingPathComponent("secon")
        if FileManager.default.isExecutableFile(atPath: destination.path),
            sameContents(source, destination)
        {
            return destination
        }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: source, to: destination)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destination.path)
            return destination
        } catch {
            return source
        }
    }

    private static func sameContents(_ lhs: URL, _ rhs: URL) -> Bool {
        guard let a = try? Data(contentsOf: lhs),
            let b = try? Data(contentsOf: rhs),
            a.count == b.count
        else { return false }
        return SHA256.hash(data: a) == SHA256.hash(data: b)
    }

    /// Only the bundled engine (or an explicit development override via the
    /// environment) is trusted. Do not pick up a same-named binary from PATH or
    /// /Applications: that binary would be installed as the root service.
    public static func discoverExecutable() -> URL? {
        if let override = ProcessInfo.processInfo.environment["SOFTETHERMAC_SECON_PATH"],
            !override.isEmpty
        {
            let url = URL(fileURLWithPath: (override as NSString).expandingTildeInPath)
            if FileManager.default.isExecutableFile(atPath: url.path) { return url }
        }
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("backend/secon").path,
            FileManager.default.isExecutableFile(atPath: bundled)
        {
            return URL(fileURLWithPath: bundled)
        }
        return nil
    }

    public func updateProfiles(_ profiles: [VPNProfile], passwords: [UUID: String]) {
        self.profiles = profiles
        self.passwords = passwords
        try? writeConfig()
    }

    public func availability() async -> BackendAvailability {
        let rawVersion = await engineVersion()
        let version =
            rawVersion
            .replacingOccurrences(of: "secon", with: "")
            .trimmingCharacters(in: .whitespaces)
        let label = version.isEmpty ? "arm64" : "arm64 · \(version)"
        return BackendAvailability(
            state: .ready(version: label),
            vpncmdPath: executable.path,
            vpnclientPath: nil,
            endpoint: "builtin",
            engine: .secon
        )
    }

    public func startService() async throws -> BackendAvailability {
        try await ensureDaemon()
        return await availability()
    }

    @discardableResult
    public func connect(profile: VPNProfile, password: String?) async throws -> VPNConnectionInfo {
        // Defense in depth: never start a connection without an explicit
        // certificate pin. The UI confirms (or the user preconfigured) it first.
        guard let pin = profile.serverCertificateSHA256, !pin.isEmpty else {
            throw SeconBackendError.connectFailed(
                L10n.s("服务器证书尚未固定，拒绝连接。", "The server certificate is not pinned; refusing to connect.")
            )
        }
        if let password, !password.isEmpty {
            passwords[profile.id] = password
        }
        try writeConfig()
        try await ensureDaemon()
        _ = try await runCLI(["reload"], timeout: 15)

        let name = SeconConfigBuilder.profileName(for: profile)
        let result = try await runCLI(["connect", name], timeout: 80)
        guard result.exitCode == 0 else {
            throw SeconBackendError.connectFailed(Self.clean(result.combinedOutput))
        }
        guard let info = try await status(for: profile), SeconStatusParser.isConnected(info) else {
            throw SeconBackendError.connectFailed(
                L10n.s("连接已建立，但未能读取连接状态。", "The connection was established but its status could not be read.")
            )
        }
        return info
    }

    public func disconnect(profile: VPNProfile) async throws {
        let name = SeconConfigBuilder.profileName(for: profile)
        guard await daemonReachable() else { return }
        let result = try await runCLI(["disconnect", name], timeout: 20)
        if result.exitCode != 0 {
            let output = result.combinedOutput.lowercased()
            if output.contains("not connected") || output.contains("no such") {
                return
            }
            throw SeconBackendError.commandFailed(Self.clean(result.combinedOutput))
        }
    }

    public func status(for profile: VPNProfile) async throws -> VPNConnectionInfo? {
        guard await daemonReachable() else { return nil }
        let name = SeconConfigBuilder.profileName(for: profile)
        let result = try await runCLI(["status", name], timeout: 15)
        guard result.exitCode == 0 else {
            let output = result.combinedOutput.lowercased()
            if output.contains("no such") || output.contains("daemon") { return nil }
            return nil
        }
        return SeconStatusParser.parse(result.stdout)
    }

    public func updateStoredPassword(for profile: VPNProfile, password: String) async throws {
        passwords[profile.id] = password
        try writeConfig()
        guard await daemonReachable() else { return }
        _ = try await runCLI(["reload"], timeout: 15)
    }

    /// Stops a daemon left over from an older bundled secon build so that the
    /// next connect starts the new engine (and clears old routing). Returns true
    /// when an outdated daemon was stopped.
    @discardableResult
    public func reconcileDaemonVersion() async -> Bool {
        guard await daemonReachable() else { return false }
        if await daemonVersionMatches() { return false }
        // A launchd-managed service is updated on the next connect (which
        // reinstalls the binary with one administrator authorization). Do not
        // send API shutdown to it here: launchd would keep restarting the old
        // binary until the service is booted out.
        if FileManager.default.fileExists(atPath: SeconServicePlist.plistPath) { return false }
        await shutdownDaemon()
        return true
    }

    public func removeAccount(for profile: VPNProfile) async {
        profiles.removeAll(where: { $0.id == profile.id })
        passwords[profile.id] = nil
        try? writeConfig()
        guard await daemonReachable() else { return }
        _ = try? await runCLI(["reload"], timeout: 15)
    }

    // MARK: - Config

    private func writeConfig() throws {
        var isDirectory: ObjCBool = false
        if !FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let valid = profiles.filter { $0.validationErrors.isEmpty }
        let content = SeconConfigBuilder.config(
            profiles: valid,
            passwords: passwords,
            socket: socketURL.path
        )
        guard let data = content.data(using: .utf8) else {
            throw SeconBackendError.commandFailed("Unable to encode secon config")
        }
        try data.write(to: configURL, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: configURL.path)
    }

    // MARK: - Daemon

    private static let serviceLabel = SeconServicePlist.label
    private var serviceLoaded: Bool {
        get async {
            let result = try? await ProcessRunner.run(
                executable: URL(fileURLWithPath: "/bin/launchctl"),
                arguments: ["print", "system/\(Self.serviceLabel)"],
                timeout: 5
            )
            return result?.exitCode == 0
        }
    }

    private func ensureDaemon() async throws {
        try writeConfig()

        if await managedServiceReady() {
            if await daemonReachable() {
                await writeVersionMarker()
                return
            }
            // launchd may still be starting/restarting the daemon.
            if await waitForDaemon(timeout: 8) {
                await writeVersionMarker()
                return
            }
            // The service is already installed and current. Do not prompt for
            // an administrator password again just because it is unhealthy.
            let tail = logTail()
            throw SeconBackendError.daemonStartFailed(
                L10n.s(
                    "后台连接服务已安装但未响应。请检查日志或重新安装服务。\n日志：\(logURL.path)\n\(tail)",
                    "The background connection service is installed but not responding. Check the log or reinstall the service.\nLog: \(logURL.path)\n\(tail)"
                )
            )
        } else if await daemonReachable(), !(await serviceLoaded) {
            // Stop a daemon started by an older app version before handing the
            // socket over to the launchd-managed service.
            await shutdownDaemon()
        }

        try await installManagedService()
        guard await waitForDaemon(timeout: 20) else {
            let tail = logTail()
            throw SeconBackendError.daemonStartFailed(
                L10n.s(
                    "后台服务启动超时。请检查管理员授权是否被取消。\n日志：\(logURL.path)\n\(tail)",
                    "The background service did not start. Check whether administrator authorization was cancelled.\nLog: \(logURL.path)\n\(tail)"
                )
            )
        }
        await writeVersionMarker()
    }

    private func waitForDaemon(timeout: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await daemonReachable() { return true }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return await daemonReachable()
    }

    private func managedServiceReady() async -> Bool {
        let fileManager = FileManager.default
        guard fileManager.isExecutableFile(atPath: SeconServicePlist.installedExecutablePath),
            let plist = try? String(contentsOfFile: SeconServicePlist.plistPath, encoding: .utf8),
            plist.contains(SeconServicePlist.xmlEscape(configURL.path)),
            plist.contains(SeconServicePlist.xmlEscape(socketURL.path)),
            await serviceLoaded
        else {
            return false
        }
        let expected = await engineVersion()
        guard !expected.isEmpty else { return false }
        let installed = await version(of: URL(fileURLWithPath: SeconServicePlist.installedExecutablePath))
        return installed == expected
    }

    private func version(of executableURL: URL) async -> String {
        var environment = ProcessInfo.processInfo.environment
        environment["SECON_LANG"] = "en"
        guard
            let result = try? await ProcessRunner.run(
                executable: executableURL,
                arguments: ["version"],
                environment: environment,
                timeout: 8
            ), result.exitCode == 0
        else {
            return ""
        }
        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func installManagedService() async throws {
        let plist = SeconServicePlist.build(
            executablePath: SeconServicePlist.installedExecutablePath,
            configPath: configURL.path,
            socketPath: socketURL.path,
            logPath: logURL.path
        )
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        } catch {
            throw SeconBackendError.daemonStartFailed(error.localizedDescription)
        }
        // Embed the plist in the admin script instead of staging it in the user
        // directory: a same-user process must not be able to race the file that
        // gets installed under /Library/LaunchDaemons.
        let plistBase64 = Data(plist.utf8).base64EncodedString()
        let privilegedDir = (SeconServicePlist.installedExecutablePath as NSString).deletingLastPathComponent
        let shell =
            "set -e; umask 022; "
            + "/bin/mkdir -p \(shellQuote(privilegedDir)); "
            + "/usr/bin/install -m 0755 -o root -g wheel \(shellQuote(serviceSource.path)) \(shellQuote(SeconServicePlist.installedExecutablePath)); "
            + "/usr/bin/printf '%s' \(shellQuote(plistBase64)) | /usr/bin/base64 -D > \(shellQuote(SeconServicePlist.plistPath)); "
            + "/usr/sbin/chown root:wheel \(shellQuote(SeconServicePlist.plistPath)); "
            + "/bin/chmod 0644 \(shellQuote(SeconServicePlist.plistPath)); "
            + "/bin/launchctl bootout system/\(Self.serviceLabel) >/dev/null 2>&1 || true; "
            + "/bin/sleep 1; "
            + "/bin/rm -f \(shellQuote(logURL.path)) 2>/dev/null || true; "
            + "/bin/launchctl bootstrap system \(shellQuote(SeconServicePlist.plistPath)) "
            + "|| (/bin/sleep 2; /bin/launchctl bootstrap system \(shellQuote(SeconServicePlist.plistPath))); "
            + "/bin/launchctl enable system/\(Self.serviceLabel) >/dev/null 2>&1 || true"
        let prompt = L10n.s(
            "SoftEtherMac 需要一次管理员授权来安装后台连接服务（以后连接无需再次输入密码）",
            "SoftEtherMac needs one-time administrator authorization to install its background connection service (later connections will not ask again)"
        )
        let script =
            "do shell script \"\(appleScriptEscape(shell))\" "
            + "with prompt \"\(appleScriptEscape(prompt))\" with administrator privileges"
        let result: ProcessResult
        do {
            result = try await ProcessRunner.run(
                executable: URL(fileURLWithPath: "/usr/bin/osascript"),
                arguments: ["-e", script],
                timeout: 90
            )
        } catch {
            throw SeconBackendError.daemonStartFailed(error.localizedDescription)
        }
        guard result.exitCode == 0 else {
            throw SeconBackendError.daemonStartFailed(Self.clean(result.combinedOutput))
        }
    }

    private func writeVersionMarker() async {
        let version = await engineVersion()
        if let data = version.data(using: .utf8) {
            try? data.write(to: versionMarkerURL, options: .atomic)
        }
    }

    private func logTail() -> String {
        guard let data = try? Data(contentsOf: logURL),
            let text = String(data: data, encoding: .utf8)
        else {
            return L10n.s("（暂无日志）", "(no log yet)")
        }
        return
            text
            .split(separator: "\n")
            .suffix(6)
            .joined(separator: "\n")
    }

    private func daemonReachable() async -> Bool {
        guard FileManager.default.fileExists(atPath: socketURL.path) else { return false }
        let result = try? await runCLI(["status"], timeout: 8)
        return result?.exitCode == 0
    }

    private func daemonVersionMatches() async -> Bool {
        guard let expected = try? String(contentsOf: versionMarkerURL, encoding: .utf8) else {
            return false
        }
        let actual = await engineVersion()
        return !actual.isEmpty && expected.trimmingCharacters(in: .whitespacesAndNewlines) == actual
    }

    private func shutdownDaemon() async {
        _ = try? await ProcessRunner.run(
            executable: URL(fileURLWithPath: "/usr/bin/curl"),
            arguments: [
                "--unix-socket", socketURL.path,
                "-sS", "-X", "POST", "http://secon/v1/shutdown",
            ],
            timeout: 8
        )
        for _ in 0..<20 {
            try? await Task.sleep(nanoseconds: 200_000_000)
            if !(await daemonReachable()) { return }
        }
    }

    private func engineVersion() async -> String {
        if !cachedVersion.isEmpty { return cachedVersion }
        if let result = try? await runCLI(["version"], timeout: 8), result.exitCode == 0 {
            cachedVersion = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return cachedVersion
    }

    // MARK: - CLI

    private func runCLI(_ arguments: [String], timeout: TimeInterval) async throws -> ProcessResult {
        var environment = ProcessInfo.processInfo.environment
        environment["SECON_SOCKET"] = socketURL.path
        environment["SECON_LANG"] = "en"
        return try await ProcessRunner.run(
            executable: executable,
            arguments: arguments,
            environment: environment,
            timeout: timeout
        )
    }

    private func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func appleScriptEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static func clean(_ output: String) -> String {
        output
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .suffix(8)
            .joined(separator: "\n")
    }
}

public actor BackendRouter {
    private var settings: AppSettings
    private let vpncmd: SoftEtherBackend
    private let secon: SeconBackend?
    private var preferSecon: Bool

    public init(settings: AppSettings) {
        self.settings = settings
        self.vpncmd = SoftEtherBackend(settings: settings)
        self.secon = SeconBackend()
        let engine = ProcessInfo.processInfo.environment["SOFTETHERMAC_ENGINE"]?.lowercased()
        self.preferSecon =
            engine != "vpncmd"
            && settings.enginePreference != "vpncmd"
            && self.secon != nil
    }

    public func update(settings: AppSettings) async {
        self.settings = settings
        let engine = ProcessInfo.processInfo.environment["SOFTETHERMAC_ENGINE"]?.lowercased()
        self.preferSecon =
            engine != "vpncmd"
            && settings.enginePreference != "vpncmd"
            && secon != nil
        await vpncmd.update(settings: settings)
    }

    public func usesBuiltInEngine() -> Bool {
        preferSecon && secon != nil
    }

    public func updateProfiles(_ profiles: [VPNProfile], passwords: [UUID: String]) async {
        await secon?.updateProfiles(profiles, passwords: passwords)
    }

    public func availability() async -> BackendAvailability {
        if preferSecon, let secon {
            return await secon.availability()
        }
        return await vpncmd.availability()
    }

    public func startService() async throws -> BackendAvailability {
        if preferSecon, let secon {
            return try await secon.startService()
        }
        return try await vpncmd.startService()
    }

    public func connect(profile: VPNProfile, password: String?) async throws -> VPNConnectionInfo {
        if preferSecon, let secon {
            return try await secon.connect(profile: profile, password: password)
        }
        return try await vpncmd.connect(profile: profile, password: password)
    }

    public func disconnect(profile: VPNProfile) async throws {
        if preferSecon, let secon {
            try await secon.disconnect(profile: profile)
            return
        }
        try await vpncmd.disconnect(profile: profile)
    }

    public func status(for profile: VPNProfile) async throws -> VPNConnectionInfo? {
        if preferSecon, let secon {
            return try await secon.status(for: profile)
        }
        return try await vpncmd.status(for: profile)
    }

    @discardableResult
    public func reconcileDaemonVersion() async -> Bool {
        if preferSecon, let secon {
            return await secon.reconcileDaemonVersion()
        }
        return false
    }

    public func updateStoredPassword(for profile: VPNProfile, password: String) async throws {
        if preferSecon, let secon {
            try await secon.updateStoredPassword(for: profile, password: password)
            return
        }
        try await vpncmd.updateStoredPassword(for: profile, password: password)
    }

    public func removeAccount(for profile: VPNProfile) async {
        if preferSecon, let secon {
            await secon.removeAccount(for: profile)
            return
        }
        await vpncmd.removeAccount(for: profile)
    }
}
