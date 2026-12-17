import AppKit
import Foundation
import SoftEtherCore
import SwiftUI

struct LogEntry: Identifiable, Equatable {
    enum Level: String {
        case info
        case success
        case warning
        case error
    }

    let id = UUID()
    let date: Date
    let level: Level
    let message: String
}

struct ToastMessage: Identifiable, Equatable {
    enum Kind {
        case success
        case info
        case error
    }

    let id = UUID()
    let text: String
    let kind: Kind
}

struct AppAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

struct ProfileEditorContext: Identifiable {
    let id = UUID()
    let profile: VPNProfile
    let isNew: Bool
}

struct PasswordPromptContext: Identifiable {
    let id = UUID()
    let profileID: UUID
    let profileName: String
}

struct PendingImport: Identifiable {
    let id = UUID()
    let data: Data
    let filename: String
}

struct PendingTrustContext: Identifiable {
    let id = UUID()
    let profileID: UUID
    let profileName: String
    let certificate: ServerCertificateInfo
    let passwordOverride: String?
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var profiles: [VPNProfile] = []
    @Published var selection: UUID? {
        didSet {
            guard hasLoaded, !isResettingSelection else { return }
            settings.lastSelectedProfileID = selection
        }
    }
    @Published private(set) var states: [UUID: VPNConnectionState] = [:]
    @Published private(set) var connectedSince: [UUID: Date] = [:]
    /// Persisted cumulative upload/download totals and recent sessions per profile.
    @Published private(set) var trafficRecords: [UUID: TrafficRecord] = [:]
    /// Instantaneous upload/download rates computed between status polls.
    @Published private(set) var trafficRates: [UUID: TrafficRate] = [:]
    /// Incremented when the UI language changes so the view tree refreshes.
    @Published private(set) var languageRevision = 0
    @Published private(set) var availability: BackendAvailability
    @Published private(set) var isCheckingBackend = false
    @Published private(set) var isStartingService = false
    @Published private(set) var logs: [LogEntry] = []
    @Published var settings: AppSettings {
        didSet {
            guard hasLoaded else { return }
            persistSettings()
            let languageChanged = oldValue.languagePreference != settings.languagePreference
            L10n.setPreference(settings.languagePreference)
            if languageChanged { languageRevision += 1 }
            AppModel.applyAppearance(settings.appearancePreference)
            let settings = settings
            Task { await backend.update(settings: settings) }
        }
    }
    @Published var editorContext: ProfileEditorContext?
    @Published var passwordPrompt: PasswordPromptContext?
    @Published var pendingImport: PendingImport?
    @Published var pendingTrust: PendingTrustContext?
    @Published var showExportSheet = false
    @Published var showImportPicker = false
    @Published var showLogs = false
    @Published var showPasswordChange = false
    @Published var showSettings = false
    @Published var showBackendSetup = false
    @Published var alert: AppAlert?
    @Published var toast: ToastMessage?

    let isDemo: Bool
    let keychain: KeychainStore
    private let store: ProfileStore
    private let trafficStore: TrafficStore
    private let backend: BackendRouter
    private let passwordService = SoftEtherPasswordService()
    private var hasLoaded = false
    private var isResettingSelection = false
    private var connectTasks: [UUID: Task<Void, Never>] = [:]
    private var trafficTrackers: [UUID: TrafficTracker] = [:]
    private var trafficRateMeters: [UUID: TrafficRateMeter] = [:]
    private var trafficSaveErrorLogged = false
    private var pollTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    init(demo: Bool = ProcessInfo.processInfo.arguments.contains("--demo")) {
        self.isDemo = demo
        let store = ProfileStore()
        self.store = store
        self.trafficStore = TrafficStore(directory: store.directory)
        self.keychain = KeychainStore()
        let loadedSettings = store.loadSettings()
        self.settings = loadedSettings
        L10n.setPreference(loadedSettings.languagePreference)
        AppModel.applyAppearance(loadedSettings.appearancePreference)
        self.backend = BackendRouter(settings: loadedSettings)
        self.availability = BackendAvailability(
            state: .executableMissing,
            vpncmdPath: nil,
            vpnclientPath: nil,
            endpoint: loadedSettings.serviceEndpoint
        )

        if demo {
            let arguments = ProcessInfo.processInfo.arguments
            let demoLanguage =
                arguments.first(where: { $0.hasPrefix("--demo-language=") })
                .map { String($0.dropFirst("--demo-language=".count)) }
                ?? AppLanguage.simplifiedChinese.rawValue
            let demoAppearance =
                arguments.first(where: { $0.hasPrefix("--demo-appearance=") })
                .map { String($0.dropFirst("--demo-appearance=".count)) }
                ?? "light"
            self.settings = AppSettings(
                backendPath: nil,
                serviceEndpoint: "localhost",
                autoConnectSavedProfiles: false,
                pollInterval: 2.0,
                showMenuBarExtra: true,
                lastSelectedProfileID: nil,
                enginePreference: "auto",
                hideDockWhenWindowClosed: true,
                languagePreference: demoLanguage,
                appearancePreference: demoAppearance
            )
            L10n.setPreference(demoLanguage)
            AppModel.applyAppearance(demoAppearance)
            if arguments.contains("--demo-welcome") {
                setupDemoWelcome()
            } else {
                setupDemoData()
            }
            hasLoaded = true
            scheduleDemoSheetIfRequested()
        } else {
            do {
                let records = try trafficStore.load()
                trafficRecords = records
                for (id, record) in records {
                    trafficTrackers[id] = TrafficTracker(record: record)
                }
            } catch {
                appendLog(
                    .warning,
                    L10n.s(
                        "读取流量记录失败：\(error.localizedDescription)",
                        "Could not read traffic records: \(error.localizedDescription)"))
            }
            do {
                profiles = try store.load()
            } catch {
                profiles = []
                appendLog(
                    .error,
                    L10n.s(
                        "读取本地配置失败：\(error.localizedDescription)",
                        "Could not read local profiles: \(error.localizedDescription)"))
            }
            if let last = loadedSettings.lastSelectedProfileID,
                profiles.contains(where: { $0.id == last })
            {
                selection = last
            } else {
                selection = profiles.first?.id
            }
            hasLoaded = true
            startPolling()
            Task { await bootstrap() }
        }
    }

    private func scheduleDemoSheetIfRequested() {
        let arguments = ProcessInfo.processInfo.arguments
        let delay: TimeInterval = 0.6
        if arguments.contains("--demo-editor") {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                let profile = self.profiles.first ?? VPNProfile()
                self.editorContext = ProfileEditorContext(profile: profile, isNew: false)
            }
        } else if arguments.contains("--demo-export") {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.showExportSheet = true
            }
        } else if arguments.contains("--demo-password") {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.showPasswordChange = true
            }
        } else if arguments.contains("--demo-new") {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.beginNewProfile()
            }
        } else if arguments.contains("--demo-settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.showSettings = true
            }
        } else if arguments.contains("--demo-backend-setup") {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.showBackendSetup = true
            }
        }
    }

    deinit {
        pollTask?.cancel()
        for task in connectTasks.values { task.cancel() }
    }

    // MARK: - Derived state

    var selectedProfile: VPNProfile? {
        guard let selection else { return nil }
        return profiles.first(where: { $0.id == selection })
    }

    func profile(id: UUID) -> VPNProfile? {
        profiles.first(where: { $0.id == id })
    }

    func state(for profile: VPNProfile) -> VPNConnectionState {
        states[profile.id] ?? .disconnected
    }

    func state(for id: UUID) -> VPNConnectionState {
        states[id] ?? .disconnected
    }

    func password(for profile: VPNProfile) -> String? {
        keychain.password(for: profile.id)
    }

    var connectedProfileCount: Int {
        states.values.filter(\.isConnected).count
    }

    var anyConnected: Bool {
        connectedProfileCount > 0
    }

    var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.1.0"
    }

    // MARK: - Bootstrap

    private func bootstrap() async {
        await syncBackendProfilesNow()
        if await backend.reconcileDaemonVersion() {
            appendLog(
                .info,
                L10n.s(
                    "连接引擎已更新，旧的后台服务已停止，下次连接会自动启动新版本。",
                    "The connection engine was updated; the old background service was stopped and will be restarted on the next connect."
                ))
        }
        await checkBackend()
        await adoptExistingConnections()
        finalizeStaleTrafficSessions()
        if ProcessInfo.processInfo.arguments.contains("--autoconnect-first"),
            availability.isReady,
            let first = profiles.first,
            state(for: first) == .disconnected
        {
            connect(first.id)
        }
        await autoConnectSavedProfiles()
    }

    private func passwordsSnapshot() -> [UUID: String] {
        var result: [UUID: String] = [:]
        for profile in profiles {
            if let password = keychain.password(for: profile.id) {
                result[profile.id] = password
            }
        }
        return result
    }

    private func syncBackendProfilesNow() async {
        await backend.updateProfiles(profiles, passwords: passwordsSnapshot())
    }

    private func syncBackendProfiles() {
        let profiles = profiles
        let passwords = passwordsSnapshot()
        Task { await backend.updateProfiles(profiles, passwords: passwords) }
    }

    private func setupDemoData() {
        let officeID = UUID(uuidString: "7A9D3B52-7E3B-4D71-9D76-0A8E30C42A11")!
        let tokyoID = UUID(uuidString: "CB1A5144-9A03-4A0D-9B5E-5F4FD8D3B5C2")!
        let labID = UUID(uuidString: "1E3A6B8C-2D4F-4A6B-8C0D-3E5F7A9B1C2D")!
        profiles = [
            VPNProfile(
                id: officeID,
                name: L10n.s("公司内网", "Office Network"),
                host: "vpn.acme.example",
                port: 443,
                hub: "VPN",
                username: "demo-user",
                nicName: "VPN",
                notes: L10n.s("研发与内网服务", "Engineering and internal services"),
                lastConnectedAt: Date().addingTimeInterval(-3600),
                accountName: "MacClient-7a9d3b52"
            ),
            VPNProfile(
                id: tokyoID,
                name: L10n.s("东京节点", "Tokyo Relay"),
                host: "tokyo.vpn.example",
                port: 5555,
                hub: "VPNGATE",
                username: "demo-user",
                nicName: "VPN",
                notes: L10n.s("用于访问日本区服务", "Access services in Japan"),
                accountName: "MacClient-cb1a5144"
            ),
            VPNProfile(
                id: labID,
                name: L10n.s("家庭实验室", "Home Lab"),
                host: "192.0.2.10",
                port: 443,
                hub: "LAB",
                username: "lab-user",
                nicName: "VPN",
                notes: L10n.s("NAS 与测试环境", "NAS and test environment"),
                accountName: "MacClient-1e3a6b8c"
            ),
        ]
        availability = demoAvailability()
        selection = officeID
        connectedSince[officeID] = Date().addingTimeInterval(-2_745)
        states[officeID] = .connected(
            VPNConnectionInfo(
                connectedAt: Date().addingTimeInterval(-2_745),
                sessionStatus: "Connection Completed (Session Established)",
                serverName: "vpn.acme.example",
                encryption: "Enabled (AES-256-GCM)",
                uploadBytes: 18_432_000,
                downloadBytes: 92_184_576
            ))
        trafficRates[officeID] = TrafficRate(
            uploadBytesPerSecond: 79 * 1024,
            downloadBytesPerSecond: 2.1 * 1024 * 1024,
            updatedAt: Date()
        )
        trafficRecords[officeID] = TrafficRecord(
            totals: TrafficTotals(
                uploadBytes: 1_286_400_000,
                downloadBytes: 12_884_901_888,
                sessionCount: 18,
                updatedAt: Date()
            ),
            sessions: [
                TrafficSession(
                    startedAt: Date().addingTimeInterval(-86_400),
                    endedAt: Date().addingTimeInterval(-82_800),
                    uploadBytes: 86_400_000,
                    downloadBytes: 945_000_000
                ),
                TrafficSession(
                    startedAt: Date().addingTimeInterval(-2_745),
                    uploadBytes: 18_432_000,
                    downloadBytes: 92_184_576
                ),
            ]
        )
        appendLog(.info, L10n.s("演示模式：已载入示例连接", "Demo mode: sample profiles loaded"))
    }

    private func demoAvailability() -> BackendAvailability {
        BackendAvailability(
            state: .ready(version: "arm64 · 0.2.4"),
            vpncmdPath: "Ridgeway.app/Contents/Resources/backend/secon",
            vpnclientPath: nil,
            endpoint: "builtin",
            engine: .secon
        )
    }

    private func setupDemoWelcome() {
        profiles = []
        selection = nil
        availability = demoAvailability()
    }

    // MARK: - Backend

    func checkBackend(showToast: Bool = false) async {
        guard !isDemo else { return }
        isCheckingBackend = true
        defer { isCheckingBackend = false }
        let availability = await backend.availability()
        self.availability = availability
        if availability.isReady {
            appendLog(
                .success,
                L10n.s("VPN Client 服务已连接：\(availability.summary)", "VPN Client service ready: \(availability.summary)"))
            if showToast { showToastMessage(L10n.s("后端服务可用", "Backend service ready"), kind: .success) }
        } else {
            appendLog(.warning, L10n.s("后端不可用：\(availability.summary)", "Backend unavailable: \(availability.summary)"))
            if showToast { showToastMessage(availability.summary, kind: .error) }
        }
    }

    func startBackendService() async {
        guard !isDemo else { return }
        guard !isStartingService else { return }
        isStartingService = true
        defer { isStartingService = false }
        do {
            availability = try await backend.startService()
            if availability.isReady {
                appendLog(.success, L10n.s("VPN Client 服务已启动", "VPN Client service started"))
                showToastMessage(L10n.s("VPN Client 服务已启动", "VPN Client service started"), kind: .success)
                await adoptExistingConnections()
            } else {
                appendLog(
                    .warning,
                    L10n.s("服务启动后仍不可用：\(availability.summary)", "Service still unavailable: \(availability.summary)"))
                showAlert(L10n.s("服务未就绪", "Service not ready"), availability.summary)
            }
        } catch {
            appendLog(.error, error.localizedDescription)
            showAlert(L10n.s("无法启动服务", "Could not start service"), error.localizedDescription)
        }
    }

    func setBackendPath(_ path: String?) {
        settings.backendPath = path
        Task { await checkBackend(showToast: true) }
    }

    func selectEngine(_ preference: String) {
        settings.enginePreference = preference
        Task {
            await backend.update(settings: settings)
            await checkBackend(showToast: true)
        }
    }

    private func adoptExistingConnections() async {
        guard availability.isReady else { return }
        for profile in profiles where state(for: profile) == .disconnected {
            guard let info = try? await backend.status(for: profile) else { continue }
            if SoftEtherBackend.isConnected(info) {
                states[profile.id] = .connected(withConnectedAt(info, id: profile.id))
                connectedSince[profile.id] = Date()
                recordTraffic(info, id: profile.id)
                appendLog(.info, L10n.s("已接管现有连接：\(profile.name)", "Adopted existing session: \(profile.name)"))
            }
        }
    }

    private func autoConnectSavedProfiles() async {
        guard settings.autoConnectSavedProfiles, availability.isReady else { return }
        for profile in profiles where profile.autoConnect {
            guard state(for: profile) == .disconnected else { continue }
            if profile.authType == .password && (password(for: profile)?.isEmpty ?? true) {
                appendLog(
                    .warning,
                    L10n.s("跳过自动连接（缺少密码）：\(profile.name)", "Skipped auto-connect (no password): \(profile.name)"))
                continue
            }
            connect(profile.id)
        }
    }

    // MARK: - Connect / disconnect

    func connect(_ profileID: UUID, passwordOverride: String? = nil) {
        guard let profile = profile(id: profileID) else { return }
        guard connectTasks[profileID] == nil else { return }
        if state(for: profile).isConnected { return }
        if isDemo {
            simulateConnect(profile)
            return
        }
        if !profile.validationErrors.isEmpty {
            showAlert(
                L10n.s("连接配置不完整", "Incomplete connection settings"),
                profile.validationErrors.compactMap(\.errorDescription).joined(separator: "\n"))
            return
        }

        let password = passwordOverride ?? (profile.rememberPassword ? password(for: profile) : nil)
        if profile.authType == .password && (password?.isEmpty ?? true) {
            passwordPrompt = PasswordPromptContext(profileID: profile.id, profileName: profile.name)
            return
        }

        trafficRateMeters[profileID] = nil
        trafficRates[profileID] = nil
        states[profileID] = .connecting
        appendLog(
            .info,
            L10n.s(
                "正在连接 \(profile.name)（\(profile.displayAddress)）",
                "Connecting \(profile.name) (\(profile.displayAddress))"))

        connectTasks[profileID] = Task { [weak self] in
            guard let self else { return }
            defer { self.connectTasks[profileID] = nil }
            do {
                guard await self.ensureBackendReady() else {
                    self.states[profileID] = .disconnected
                    return
                }
                let connectProfile = profile
                if connectProfile.serverCertificateSHA256 == nil {
                    // Never let the first connection silently trust an unknown
                    // server: the user must confirm the SHA-256 fingerprint
                    // before any password is sent.
                    do {
                        let certificate = try await self.passwordService.probeCertificate(
                            host: profile.host,
                            port: profile.port
                        )
                        self.pendingTrust = PendingTrustContext(
                            profileID: profileID,
                            profileName: profile.name,
                            certificate: certificate,
                            passwordOverride: password
                        )
                        self.states[profileID] = .disconnected
                        self.appendLog(
                            .info,
                            L10n.s(
                                "首次连接：等待确认服务器证书指纹 \(certificate.fingerprintSHA256.prefix(16))…",
                                "First connection: waiting for server certificate fingerprint \(certificate.fingerprintSHA256.prefix(16))… to be confirmed"
                            ))
                        return
                    } catch {
                        self.states[profileID] = .failed(error.localizedDescription)
                        self.appendLog(
                            .error,
                            L10n.s(
                                "无法验证服务器证书，已中止连接：\(error.localizedDescription)",
                                "Could not verify the server certificate; connection aborted: \(error.localizedDescription)"
                            ))
                        self.showAlert(
                            L10n.s("无法验证服务器证书", "Could not verify server certificate"),
                            L10n.s(
                                "无法读取服务器证书，已中止连接。请检查服务器地址、端口和网络后重试。",
                                "The server certificate could not be read, so the connection was aborted. Check the server address, port and network and try again."
                            )
                        )
                        return
                    }
                }
                let info = try await self.backend.connect(profile: connectProfile, password: password)
                try Task.checkCancellation()
                let connectedInfo = self.withConnectedAt(info, id: profileID)
                self.states[profileID] = .connected(connectedInfo)
                self.connectedSince[profileID] = connectedInfo.connectedAt ?? Date()
                self.recordTraffic(connectedInfo, id: profileID)
                self.markProfileConnected(profileID)
                self.appendLog(.success, L10n.s("已连接：\(profile.name)", "Connected: \(profile.name)"))
                self.showToastMessage(L10n.s("\(profile.name) 已连接", "\(profile.name) connected"), kind: .success)
            } catch is CancellationError {
                self.states[profileID] = .disconnected
            } catch {
                self.states[profileID] = .failed(error.localizedDescription)
                self.connectedSince[profileID] = nil
                self.appendLog(
                    .error,
                    L10n.s(
                        "连接失败：\(error.localizedDescription)",
                        "Connection failed: \(error.localizedDescription)"))
                self.showAlert(L10n.s("连接失败", "Connection failed"), error.localizedDescription)
            }
        }
    }

    func confirmPendingTrust() {
        guard let pending = pendingTrust else { return }
        pendingTrust = nil
        trustCertificate(profileID: pending.profileID, info: pending.certificate)
        connect(pending.profileID, passwordOverride: pending.passwordOverride)
    }

    func cancelPendingTrust() {
        guard let pending = pendingTrust else { return }
        pendingTrust = nil
        appendLog(
            .info,
            L10n.s(
                "已取消信任服务器证书：\(pending.profileName)",
                "Cancelled server certificate trust: \(pending.profileName)"
            ))
    }

    func submitPassword(_ password: String, remember: Bool) {
        guard let prompt = passwordPrompt else { return }
        if remember {
            try? keychain.setPassword(password, for: prompt.profileID)
        } else {
            keychain.deletePassword(for: prompt.profileID)
        }
        passwordPrompt = nil
        connect(prompt.profileID, passwordOverride: password)
    }

    func disconnect(_ profileID: UUID) {
        guard let profile = profile(id: profileID) else { return }
        if isDemo {
            endTrafficSession(for: profileID)
            states[profileID] = .disconnected
            connectedSince[profileID] = nil
            showToastMessage(L10n.s("\(profile.name) 已断开", "\(profile.name) disconnected"), kind: .info)
            return
        }
        connectTasks[profileID]?.cancel()
        connectTasks[profileID] = nil
        states[profileID] = .disconnecting
        Task { [weak self] in
            guard let self else { return }
            // Take one last reading so traffic since the previous poll is not lost.
            if let info = try? await self.backend.status(for: profile), SoftEtherBackend.isConnected(info) {
                self.recordTraffic(info, id: profileID)
            }
            do {
                try await self.backend.disconnect(profile: profile)
                self.endTrafficSession(for: profileID)
                self.states[profileID] = .disconnected
                self.connectedSince[profileID] = nil
                self.appendLog(.info, L10n.s("已断开：\(profile.name)", "Disconnected: \(profile.name)"))
                self.showToastMessage(L10n.s("\(profile.name) 已断开", "\(profile.name) disconnected"), kind: .info)
            } catch {
                self.endTrafficSession(for: profileID)
                self.states[profileID] = .disconnected
                self.connectedSince[profileID] = nil
                self.appendLog(
                    .warning,
                    L10n.s(
                        "断开时出错：\(error.localizedDescription)",
                        "Disconnect error: \(error.localizedDescription)"))
                self.showAlert(L10n.s("断开连接失败", "Disconnect failed"), error.localizedDescription)
            }
        }
    }

    func toggleConnection(_ profileID: UUID) {
        let state = state(for: profileID)
        if state.isConnected || state.isBusy {
            disconnect(profileID)
        } else {
            connect(profileID)
        }
    }

    private func simulateConnect(_ profile: VPNProfile) {
        guard connectTasks[profile.id] == nil else { return }
        states[profile.id] = .connecting
        connectTasks[profile.id] = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            self.states[profile.id] = .connected(
                VPNConnectionInfo(
                    connectedAt: Date(),
                    sessionStatus: "Connection Completed (Session Established)",
                    serverName: profile.host,
                    encryption: "Enabled (AES-256-GCM)",
                    uploadBytes: 0,
                    downloadBytes: 0
                ))
            self.connectedSince[profile.id] = Date()
            self.connectTasks[profile.id] = nil
            self.showToastMessage(L10n.s("\(profile.name) 已连接", "\(profile.name) connected"), kind: .success)
        }
    }

    private func ensureBackendReady() async -> Bool {
        if availability.isReady { return true }
        await checkBackend()
        guard availability.isReady else {
            if case .serviceStopped = availability.state {
                showAlert(
                    L10n.s("VPN Client 服务未运行", "VPN Client service is not running"),
                    L10n.s(
                        "请先点击“启动服务”，或在终端运行 sudo vpnclient start。",
                        "Start the service first, or run sudo vpnclient start in Terminal.")
                )
            } else if case .executableMissing = availability.state {
                showBackendSetup = true
            } else {
                showAlert(L10n.s("后端不可用", "Backend unavailable"), availability.summary)
            }
            return false
        }
        return true
    }

    private func markProfileConnected(_ id: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].lastConnectedAt = Date()
        persistProfiles()
    }

    private func withConnectedAt(_ info: VPNConnectionInfo, id: UUID) -> VPNConnectionInfo {
        var copy = info
        if copy.connectedAt == nil {
            copy.connectedAt = connectedSince[id] ?? Date()
        }
        return copy
    }

    private func applyCertificatePin(profileID: UUID, fingerprint: String) async -> VPNProfile? {
        guard let index = profiles.firstIndex(where: { $0.id == profileID }) else { return nil }
        profiles[index].serverCertificateSHA256 = fingerprint
        persistProfiles()
        await syncBackendProfilesNow()
        return profiles[index]
    }

    // MARK: - Status polling

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                let interval = max(1.0, self?.settings.pollInterval ?? 2.0)
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                guard !Task.isCancelled else { break }
                await self?.pollActiveConnections()
            }
        }
    }

    private func pollActiveConnections() async {
        guard !isDemo, availability.isReady else { return }
        for profile in profiles {
            let state = state(for: profile)
            guard state.isConnected || (state == .connecting) else { continue }
            if connectTasks[profile.id] != nil { continue }
            do {
                let info = try await backend.status(for: profile)
                if let info, SoftEtherBackend.isConnected(info) {
                    if !state.isConnected {
                        connectedSince[profile.id] = connectedSince[profile.id] ?? Date()
                    }
                    states[profile.id] = .connected(withConnectedAt(info, id: profile.id))
                    recordTraffic(info, id: profile.id)
                } else if info != nil {
                    if state.isConnected {
                        endTrafficSession(for: profile.id)
                        states[profile.id] = .disconnected
                        connectedSince[profile.id] = nil
                        appendLog(.warning, L10n.s("连接已断开：\(profile.name)", "Session ended: \(profile.name)"))
                    } else {
                        states[profile.id] = .connecting
                    }
                } else if state.isConnected {
                    endTrafficSession(for: profile.id)
                    states[profile.id] = .disconnected
                    connectedSince[profile.id] = nil
                    appendLog(.warning, L10n.s("连接已断开：\(profile.name)", "Session ended: \(profile.name)"))
                }
            } catch {
                if state.isConnected {
                    endTrafficSession(for: profile.id)
                    states[profile.id] = .failed(error.localizedDescription)
                    connectedSince[profile.id] = nil
                    appendLog(
                        .error,
                        L10n.s(
                            "状态检查失败：\(error.localizedDescription)",
                            "Status check failed: \(error.localizedDescription)"))
                }
            }
        }
    }

    // MARK: - Profile editing

    func beginNewProfile() {
        editorContext = ProfileEditorContext(profile: VPNProfile(), isNew: true)
    }

    func beginEdit(_ profile: VPNProfile) {
        editorContext = ProfileEditorContext(profile: profile, isNew: false)
    }

    func saveProfile(_ profile: VPNProfile, password: String?, clearPassword: Bool) throws {
        let errors = profile.validationErrors
        if let first = errors.first { throw first }

        var normalized = profile
        normalized.name = normalized.name.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.host = normalized.host.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.hub = normalized.hub.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.username = normalized.username.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.nicName = normalized.nicName.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.notes = normalized.notes.trimmingCharacters(in: .whitespacesAndNewlines)

        if let index = profiles.firstIndex(where: { $0.id == normalized.id }) {
            var existing = profiles[index]
            existing = normalized
            if existing.accountName.isEmpty || accountNameConflicts(existing.accountName, excluding: existing.id) {
                existing.accountName = VPNProfile.makeAccountName(for: existing.id)
            }
            profiles[index] = existing
        } else {
            if normalized.accountName.isEmpty || accountNameConflicts(normalized.accountName, excluding: normalized.id)
            {
                normalized.accountName = VPNProfile.makeAccountName(for: normalized.id)
            }
            profiles.append(normalized)
        }

        if clearPassword {
            keychain.deletePassword(for: normalized.id)
        } else if let password, !password.isEmpty {
            try keychain.setPassword(password, for: normalized.id)
        } else if !normalized.rememberPassword {
            keychain.deletePassword(for: normalized.id)
        }

        persistProfiles()
        syncBackendProfiles()
        selection = normalized.id
        editorContext = nil
        appendLog(.success, L10n.s("已保存连接：\(normalized.name)", "Saved profile: \(normalized.name)"))
        showToastMessage(L10n.s("已保存", "Saved"), kind: .success)
    }

    func duplicate(_ profile: VPNProfile) {
        var copy = profile
        copy.id = UUID()
        copy.name = L10n.s("\(profile.name) 副本", "\(profile.name) copy")
        copy.accountName = VPNProfile.makeAccountName(for: copy.id)
        copy.lastConnectedAt = nil
        copy.autoConnect = false
        if let password = password(for: profile), profile.rememberPassword {
            try? keychain.setPassword(password, for: copy.id)
        }
        profiles.append(copy)
        persistProfiles()
        syncBackendProfiles()
        selection = copy.id
        showToastMessage(L10n.s("已创建副本", "Copy created"), kind: .info)
    }

    func delete(_ profile: VPNProfile) {
        if state(for: profile).isConnected || state(for: profile).isBusy {
            disconnect(profile.id)
        }
        profiles.removeAll(where: { $0.id == profile.id })
        states[profile.id] = nil
        connectedSince[profile.id] = nil
        trafficRecordRemove(profile.id)
        keychain.deletePassword(for: profile.id)
        if selection == profile.id {
            selection = profiles.first?.id
        }
        persistProfiles()
        syncBackendProfiles()
        if !isDemo {
            Task { await backend.removeAccount(for: profile) }
        }
        appendLog(.info, L10n.s("已删除连接：\(profile.name)", "Deleted profile: \(profile.name)"))
        showToastMessage(L10n.s("已删除", "Deleted"), kind: .info)
    }

    // MARK: - Traffic accounting

    func trafficRecord(for profile: VPNProfile) -> TrafficRecord {
        trafficRecords[profile.id] ?? TrafficRecord()
    }

    func resetTraffic(for profileID: UUID) {
        var tracker = TrafficTracker(record: trafficRecords[profileID] ?? TrafficRecord())
        tracker.reset()
        trafficTrackers[profileID] = tracker
        trafficRateMeters[profileID] = nil
        trafficRates[profileID] = nil
        trafficRecords[profileID] = tracker.record
        persistTraffic()
    }

    private func recordTraffic(_ info: VPNConnectionInfo, id: UUID) {
        let now = Date()
        var meter = trafficRateMeters[id] ?? TrafficRateMeter()
        if let rate = meter.ingest(upload: info.uploadBytes, download: info.downloadBytes, at: now) {
            trafficRates[id] = rate
        }
        trafficRateMeters[id] = meter

        var tracker = trafficTrackers[id] ?? TrafficTracker(record: trafficRecords[id] ?? TrafficRecord())
        let changed = tracker.ingest(upload: info.uploadBytes, download: info.downloadBytes, at: now)
        trafficTrackers[id] = tracker
        guard changed else { return }
        trafficRecords[id] = tracker.record
        persistTraffic()
    }

    private func endTrafficSession(for id: UUID) {
        trafficRateMeters[id] = nil
        trafficRates[id] = nil
        guard var tracker = trafficTrackers[id] else { return }
        tracker.endSession(at: Date())
        trafficTrackers[id] = tracker
        trafficRecords[id] = tracker.record
        persistTraffic()
    }

    /// Sessions persisted by a previous app run that are no longer connected
    /// are archived once at startup so they don't stay "active" forever.
    private func finalizeStaleTrafficSessions() {
        for profile in profiles where !state(for: profile).isConnected {
            guard trafficTrackers[profile.id]?.record.activeSession != nil else { continue }
            endTrafficSession(for: profile.id)
        }
    }

    private func trafficRecordRemove(_ id: UUID) {
        trafficTrackers[id] = nil
        trafficRateMeters[id] = nil
        trafficRates[id] = nil
        trafficRecords[id] = nil
        persistTraffic()
    }

    private func persistTraffic() {
        guard !isDemo else { return }
        do {
            try trafficStore.save(trafficRecords)
            trafficSaveErrorLogged = false
        } catch {
            guard !trafficSaveErrorLogged else { return }
            trafficSaveErrorLogged = true
            appendLog(
                .error,
                L10n.s(
                    "保存流量记录失败：\(error.localizedDescription)",
                    "Could not save traffic records: \(error.localizedDescription)"))
        }
    }

    private func accountNameConflicts(_ name: String, excluding id: UUID) -> Bool {
        profiles.contains(where: { $0.id != id && $0.accountName.caseInsensitiveCompare(name) == .orderedSame })
    }

    private func persistProfiles() {
        guard !isDemo else { return }
        do {
            try store.save(profiles)
        } catch {
            appendLog(
                .error,
                L10n.s(
                    "保存配置失败：\(error.localizedDescription)",
                    "Could not save profiles: \(error.localizedDescription)"))
        }
    }

    private static func applyAppearance(_ preference: String) {
        let appearance: NSAppearance?
        switch preference.lowercased() {
        case "light": appearance = NSAppearance(named: .aqua)
        case "dark": appearance = NSAppearance(named: .darkAqua)
        default: appearance = nil
        }
        NSApplication.shared.appearance = appearance
    }

    private func persistSettings() {
        guard !isDemo else { return }
        store.saveSettings(settings)
    }

    func trustCertificate(profileID: UUID, info: ServerCertificateInfo) {
        guard let index = profiles.firstIndex(where: { $0.id == profileID }) else { return }
        profiles[index].serverCertificateSHA256 = info.fingerprintSHA256
        persistProfiles()
        syncBackendProfiles()
        appendLog(
            .info,
            L10n.s(
                "已固定服务器证书：\(profileID.uuidString.prefix(8))",
                "Pinned server certificate for \(profileID.uuidString.prefix(8))"))
    }

    func clearCertificatePin(profileID: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == profileID }) else { return }
        profiles[index].serverCertificateSHA256 = nil
        persistProfiles()
        syncBackendProfiles()
        showToastMessage(L10n.s("已清除证书指纹", "Certificate pin cleared"), kind: .info)
    }

    func probeCertificate(for profile: VPNProfile) async throws -> ServerCertificateInfo {
        try await passwordService.probeCertificate(host: profile.host, port: profile.port)
    }

    func changeServerPassword(
        for profile: VPNProfile,
        oldPassword: String,
        newPassword: String,
        expectedFingerprint: String?
    ) async throws -> ServerCertificateInfo {
        try await passwordService.changePassword(
            host: profile.host,
            port: profile.port,
            hub: profile.hub,
            username: profile.username,
            oldPassword: oldPassword,
            newPassword: newPassword,
            expectedCertificateSHA256: expectedFingerprint
        )
    }

    func completePasswordChange(
        profileID: UUID,
        newPassword: String,
        updateSavedPassword: Bool,
        certificate: ServerCertificateInfo
    ) {
        guard let index = profiles.firstIndex(where: { $0.id == profileID }) else { return }
        profiles[index].serverCertificateSHA256 = certificate.fingerprintSHA256
        if updateSavedPassword && profiles[index].rememberPassword {
            try? keychain.setPassword(newPassword, for: profileID)
        } else if !profiles[index].rememberPassword {
            keychain.deletePassword(for: profileID)
        }
        persistProfiles()
        syncBackendProfiles()
        appendLog(.success, L10n.s("服务器密码修改成功", "Server password changed successfully"))
        showToastMessage(L10n.s("密码修改成功", "Password changed"), kind: .success)

        let profile = profiles[index]
        guard !isDemo, availability.isReady, profile.authType == .password else { return }
        Task {
            do {
                try await backend.updateStoredPassword(for: profile, password: newPassword)
                appendLog(.info, L10n.s("已同步 VPN Client 本地密码", "Updated the VPN Client service password"))
            } catch {
                appendLog(
                    .warning,
                    L10n.s(
                        "服务器密码已修改，但同步本地客户端密码失败：\(error.localizedDescription)",
                        "Server password changed, but syncing the local client password failed: \(error.localizedDescription)"
                    ))
            }
        }
    }

    // MARK: - Import / export

    func exportData(profileIDs: [UUID], includePasswords: Bool, passphrase: String?) throws -> Data {
        let selected = profiles.filter { profileIDs.contains($0.id) }
        var passwords: [UUID: String] = [:]
        if includePasswords {
            for profile in selected {
                if let password = password(for: profile) { passwords[profile.id] = password }
            }
        }
        return try ProfileTransfer.exportData(
            profiles: selected,
            passwords: passwords,
            includePasswords: includePasswords,
            passphrase: passphrase
        )
    }

    func beginImport(url: URL) {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            size > 10 * 1024 * 1024
        {
            showAlert(
                L10n.s("配置文件过大", "Profile file too large"),
                L10n.s("导入的配置文件不能超过 10 MB。", "Imported profile files must be 10 MB or smaller.")
            )
            return
        }
        do {
            let data = try Data(contentsOf: url)
            if url.pathExtension.lowercased() == "vpn" {
                _ = try importVPNFile(data: data, filename: url.lastPathComponent)
                return
            }
            let inspected = try ProfileTransfer.inspect(data: data)
            if inspected.encrypted {
                pendingImport = PendingImport(data: data, filename: url.lastPathComponent)
            } else {
                _ = try importProfiles(data: data, passphrase: nil)
            }
        } catch {
            showAlert(L10n.s("无法导入配置", "Import failed"), error.localizedDescription)
        }
    }

    @discardableResult
    func importVPNFile(data: Data, filename: String) throws -> VPNProfile {
        let imported = try VPNConfigImporter.parse(data: data, filename: filename)
        let profile = VPNProfile(
            name: uniqueProfileName(imported.profileName),
            host: imported.host,
            port: imported.port,
            hub: imported.hub,
            username: imported.username,
            authType: imported.authType,
            nicName: imported.nicName,
            autoConnect: imported.autoConnect,
            serverCertificateSHA256: imported.certificateSHA256,
            notes: imported.notes
        )
        if let credential = imported.credential {
            try keychain.setPassword(credential, for: profile.id)
        }
        profiles.append(profile)
        persistProfiles()
        syncBackendProfiles()
        selection = profile.id
        pendingImport = nil
        appendLog(.success, L10n.s("已导入 .vpn 配置：\(profile.name)", "Imported .vpn profile: \(profile.name)"))
        showToastMessage(L10n.s("已导入 .vpn 配置", "Imported .vpn profile"), kind: .success)
        if imported.ignoredProxy {
            appendLog(.warning, L10n.s(".vpn 中的代理设置未导入。", "Proxy settings from the .vpn file were not imported."))
        }
        return profile
    }

    private func uniqueProfileName(_ base: String) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let root = trimmed.isEmpty ? "Imported VPN" : trimmed
        var candidate = root
        var index = 2
        while profiles.contains(where: { $0.name.caseInsensitiveCompare(candidate) == .orderedSame }) {
            candidate = "\(root) (\(index))"
            index += 1
        }
        return candidate
    }

    @discardableResult
    func importProfiles(data: Data, passphrase: String?) throws -> Int {
        let bundle = try ProfileTransfer.importData(data, passphrase: passphrase)
        var firstImportedID: UUID?
        for var imported in bundle.profiles {
            if let index = profiles.firstIndex(where: { $0.id == imported.id }) {
                imported.accountName = profiles[index].accountName
                profiles[index] = imported
            } else {
                if imported.accountName.isEmpty || accountNameConflicts(imported.accountName, excluding: imported.id) {
                    imported.accountName = VPNProfile.makeAccountName(for: imported.id)
                }
                profiles.append(imported)
            }
            if let password = bundle.passwords[imported.id], imported.rememberPassword {
                try? keychain.setPassword(password, for: imported.id)
            }
            if firstImportedID == nil { firstImportedID = imported.id }
        }
        persistProfiles()
        syncBackendProfiles()
        if let firstImportedID {
            selection = firstImportedID
        }
        pendingImport = nil
        appendLog(.success, L10n.s("已导入 \(bundle.profiles.count) 个连接", "Imported \(bundle.profiles.count) profiles"))
        showToastMessage(
            L10n.s("已导入 \(bundle.profiles.count) 个连接", "Imported \(bundle.profiles.count) profiles"), kind: .success)
        return bundle.profiles.count
    }

    // MARK: - Logs, toast, alerts

    func appendLog(_ level: LogEntry.Level, _ message: String) {
        logs.append(LogEntry(date: Date(), level: level, message: message))
        if logs.count > 500 {
            logs.removeFirst(logs.count - 500)
        }
    }

    func showToastMessage(_ text: String, kind: ToastMessage.Kind) {
        toastTask?.cancel()
        let message = ToastMessage(text: text, kind: kind)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            toast = message
        }
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.toast?.id == message.id else { return }
                withAnimation(.easeOut(duration: 0.2)) { self.toast = nil }
            }
        }
    }

    func showAlert(_ title: String, _ message: String) {
        alert = AppAlert(title: title, message: message)
    }

    func clearLogs() {
        logs.removeAll()
    }

    func openDataFolder() {
        NSWorkspace.shared.activateFileViewerSelecting([store.profilesURL.deletingLastPathComponent()])
    }

    func openSoftEtherDownloadPage() {
        if let url = URL(string: "https://www.softether-download.com/") {
            NSWorkspace.shared.open(url)
        }
    }
}
