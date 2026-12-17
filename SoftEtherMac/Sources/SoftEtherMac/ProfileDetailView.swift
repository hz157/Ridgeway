import SoftEtherCore
import SwiftUI

struct ProfileDetailView: View {
    @EnvironmentObject private var model: AppModel
    let profile: VPNProfile

    @State private var showDeleteConfirmation = false
    @State private var isProbingCertificate = false
    @State private var probedCertificate: ServerCertificateInfo?
    @State private var showTrustDialog = false

    private var state: VPNConnectionState { model.state(for: profile) }
    private var connectedAt: Date? { model.connectedSince[profile.id] ?? state.info?.connectedAt }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if !model.availability.isReady {
                    backendBanner
                }
                ConnectionStatusCard(
                    profile: profile,
                    state: state,
                    connectedAt: connectedAt,
                    rate: model.trafficRates[profile.id],
                    onConnect: { model.connect(profile.id) },
                    onDisconnect: { model.disconnect(profile.id) }
                )
                HStack(alignment: .top, spacing: 16) {
                    loginCard
                    securityCard
                }
                trafficCard
                if !profile.notes.isEmpty {
                    notesCard
                }
                footer
            }
            .padding(24)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(detailBackground)
        .confirmationDialog(
            t("删除“\(profile.name)”？", "Delete “\(profile.name)”?"),
            isPresented: $showDeleteConfirmation
        ) {
            Button(t("删除", "Delete"), role: .destructive) {
                model.delete(profile)
            }
            Button(t("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(
                t(
                    "这会删除本地配置和钥匙串中的密码，并清理 VPN Client 服务中的账户。",
                    "This removes the local profile, its keychain password and the account in the VPN Client service."))
        }
        .alert(
            t("信任此服务器证书？", "Trust this server certificate?"),
            isPresented: $showTrustDialog,
            presenting: probedCertificate
        ) { info in
            Button(t("信任并保存", "Trust and Save")) {
                model.trustCertificate(profileID: profile.id, info: info)
                model.showToastMessage(t("已保存证书指纹", "Certificate pin saved"), kind: .success)
            }
            Button(t("取消", "Cancel"), role: .cancel) {}
        } message: { info in
            Text(
                t(
                    "SHA-256 指纹：\n\(info.formattedFingerprint)\n\n主题：\(info.subject)\n\n请与服务端管理员提供的信息核对后再信任。",
                    "SHA-256 fingerprint:\n\(info.formattedFingerprint)\n\nSubject: \(info.subject)\n\nCompare this with the value from your server administrator before trusting."
                ))
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 14) {
            AvatarView(profile: profile, size: 54)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(profile.name)
                        .font(.system(size: 23, weight: .bold, design: .rounded))
                    StatusPill(state: state)
                }
                Text(
                    "\(profile.username.isEmpty ? t("匿名", "Anonymous") : profile.username) · \(profile.displayAddress) · \(profile.hub)"
                )
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer(minLength: 12)

            connectButton

            Menu {
                Button {
                    model.beginEdit(profile)
                } label: {
                    Label(t("编辑连接…", "Edit Connection…"), systemImage: "pencil")
                }
                Button {
                    model.duplicate(profile)
                } label: {
                    Label(t("创建副本", "Duplicate"), systemImage: "plus.square.on.square")
                }
                Button {
                    model.showExportSheet = true
                } label: {
                    Label(t("导出配置…", "Export Profiles…"), systemImage: "square.and.arrow.up")
                }
                Divider()
                Button {
                    showDeleteConfirmation = true
                } label: {
                    Label(t("删除连接", "Delete Connection"), systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 18))
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 30)
            .help(t("更多操作", "More"))
        }
    }

    private var connectButton: some View {
        Button {
            if state.isConnected || state.isBusy {
                model.disconnect(profile.id)
            } else {
                model.connect(profile.id)
            }
        } label: {
            HStack(spacing: 7) {
                if state.isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                } else {
                    Image(systemName: state.isConnected ? "stop.fill" : "bolt.fill")
                        .font(.system(size: 11, weight: .bold))
                }
                Text(state.isConnected ? t("断开", "Disconnect") : t("连接", "Connect"))
            }
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(
                Capsule()
                    .fill(state.isConnected ? Theme.danger : Theme.accent)
                    .shadow(
                        color: (state.isConnected ? Theme.danger : Theme.accent).opacity(0.25),
                        radius: 8, x: 0, y: 4)
            )
        }
        .buttonStyle(.plain)
        .disabled(state == .disconnecting)
        .help(state.isConnected ? t("断开 VPN", "Disconnect VPN") : t("连接 VPN", "Connect VPN"))
    }

    // MARK: - Backend banner

    private var backendBanner: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Theme.warning.opacity(0.14))
                    .frame(width: 34, height: 34)
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.warning)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(t("VPN 后端未就绪", "VPN backend is not ready"))
                    .font(.system(size: 12.5, weight: .semibold))
                Text(model.availability.summary)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if model.isStartingService {
                ProgressView().controlSize(.small)
            } else if model.availability.vpnclientPath != nil {
                Button(t("启动服务", "Start Service")) {
                    Task { await model.startBackendService() }
                }
                .buttonStyle(HoverButtonStyle())
            }
            Button(t("重新检测", "Check")) {
                Task { await model.checkBackend(showToast: true) }
            }
            .buttonStyle(HoverButtonStyle())
            if case .executableMissing = model.availability.state {
                Button(t("安装/配置", "Set Up")) {
                    model.showBackendSetup = true
                }
                .buttonStyle(HoverButtonStyle(prominent: true))
            }
            Button {
                model.showSettings = true
            } label: {
                Text(t("设置", "Settings"))
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.07)))
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Theme.warning.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Theme.warning.opacity(0.18), lineWidth: 1)
        )
    }

    // MARK: - Cards

    private var loginCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(title: t("登录信息", "LOGIN"), subtitle: t("SoftEther 连接参数", "Connection parameters"))
                Spacer()
                Button(t("编辑", "Edit")) {
                    model.beginEdit(profile)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.accent)
            }
            Divider().opacity(0.5)
            InfoRow(icon: "server.rack", label: t("服务器", "Server"), value: profile.displayAddress)
            InfoRow(icon: "cube.transparent", label: t("虚拟 Hub", "Virtual Hub"), value: profile.hub)
            InfoRow(
                icon: "person.fill", label: t("用户名", "User"), value: profile.username.isEmpty ? "—" : profile.username)
            InfoRow(icon: "key.fill", label: t("认证方式", "Authentication"), value: profile.authType.title)
            InfoRow(icon: "network", label: t("虚拟网卡", "Adapter"), value: profile.nicName)
            InfoRow(
                icon: "arrow.clockwise.circle", label: t("自动连接", "Auto Connect"),
                value: profile.autoConnect ? t("已开启", "On") : t("关闭", "Off"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var securityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: t("安全", "SECURITY"), subtitle: t("凭据与服务器身份", "Credentials & server identity"))
            Divider().opacity(0.5)

            HStack(spacing: 9) {
                Image(systemName: hasPassword ? "checkmark.shield.fill" : "shield.slash")
                    .foregroundStyle(hasPassword ? Theme.connected : Theme.warning)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(t("登录密码", "Password"))
                        .font(.system(size: 12.5))
                    Text(
                        hasPassword
                            ? t("已保存在 macOS 钥匙串", "Saved in the macOS keychain")
                            : t("未保存，连接时会询问", "Not saved; asked when connecting")
                    )
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Button {
                model.showPasswordChange = true
            } label: {
                Label(t("修改服务器密码…", "Change Server Password…"), systemImage: "key.horizontal")
                    .font(.system(size: 11.5, weight: .semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(HoverButtonStyle())
            .disabled(profile.authType == .anonymous)

            Divider().opacity(0.5)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: profile.serverCertificateSHA256 == nil ? "checkmark.seal" : "checkmark.seal.fill")
                        .foregroundStyle(profile.serverCertificateSHA256 == nil ? Color.secondary : Theme.connected)
                        .frame(width: 20)
                    Text(t("服务器证书", "Server Certificate"))
                        .font(.system(size: 12.5))
                    Spacer()
                    if isProbingCertificate {
                        ProgressView().controlSize(.small)
                    }
                }
                if let fingerprint = profile.serverCertificateSHA256 {
                    Text(prettyFingerprint(fingerprint))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .textSelection(.enabled)
                } else {
                    Text(
                        t(
                            "尚未固定指纹。修改密码或连接时会提示验证。",
                            "No pinned fingerprint yet. You will be asked to verify it.")
                    )
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Button(t("验证证书", "Verify")) {
                        probeCertificate()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .disabled(isProbingCertificate)
                    if profile.serverCertificateSHA256 != nil {
                        Button(t("清除", "Clear")) {
                            model.clearCertificatePin(profileID: profile.id)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var trafficCard: some View {
        let record = model.trafficRecord(for: profile)
        let session = state.info
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(
                    title: t("流量统计", "TRAFFIC"),
                    subtitle: t("累计上传 / 下载流量记录", "Cumulative upload / download accounting"))
                Spacer()
                Button(t("清零", "Reset")) {
                    model.resetTraffic(for: profile.id)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            }
            Divider().opacity(0.5)

            HStack(spacing: 12) {
                TrafficMetric(
                    icon: "arrow.up.circle.fill",
                    tint: Theme.accent,
                    title: t("累计上传", "Total Up"),
                    value: record.totals.uploadBytes.byteString,
                    detail: session.flatMap(\.uploadBytes).map { t("本次 \($0.byteString)", "Session \($0.byteString)") }
                )
                TrafficMetric(
                    icon: "arrow.down.circle.fill",
                    tint: Theme.indigo,
                    title: t("累计下载", "Total Down"),
                    value: record.totals.downloadBytes.byteString,
                    detail: session.flatMap(\.downloadBytes).map {
                        t("本次 \($0.byteString)", "Session \($0.byteString)")
                    }
                )
                TrafficMetric(
                    icon: "clock.arrow.circlepath",
                    tint: Theme.warning,
                    title: t("连接次数", "Sessions"),
                    value: "\(record.totals.sessionCount)",
                    detail: record.totals.updatedAt.map {
                        t(
                            "更新于 \($0.formatted(date: .abbreviated, time: .shortened))",
                            "Updated \($0.formatted(date: .abbreviated, time: .shortened))")
                    }
                )
            }

            if !record.sessions.isEmpty {
                Divider().opacity(0.4)
                Text(t("最近记录", "Recent sessions"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                ForEach(Array(record.sessions.suffix(5).reversed())) { item in
                    HStack(spacing: 10) {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 4))
                            .foregroundStyle(.tertiary)
                        Text(sessionDateRange(item))
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("↑ \(item.uploadBytes.byteString)  ↓ \(item.downloadBytes.byteString)")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(.primary.opacity(0.8))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func sessionDateRange(_ session: TrafficSession) -> String {
        let start = session.startedAt.formatted(date: .abbreviated, time: .shortened)
        if let end = session.endedAt {
            return "\(start) – \(end.formatted(date: .omitted, time: .shortened))"
        }
        return "\(start) – \(t("进行中", "active"))"
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: t("备注", "NOTES"))
            Text(profile.notes)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var footer: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                SoftEtherMark(size: 15)
                Text("Ridgeway")
            }
            Text("·")
            Text(t("密码修改直接使用 SoftEther 协议。", "Password changes use the SoftEther protocol directly."))
            Spacer()
            if let last = profile.lastConnectedAt {
                Text(
                    t(
                        "上次连接：\(last.formatted(date: .abbreviated, time: .shortened))",
                        "Last connected: \(last.formatted(date: .abbreviated, time: .shortened))"))
            }
        }
        .font(.system(size: 10.5))
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 4)
    }

    private var detailBackground: some View {
        LinearGradient(
            colors: [
                Color(nsColor: .windowBackgroundColor),
                Theme.accent.opacity(0.025),
                Color(nsColor: .windowBackgroundColor),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private var hasPassword: Bool {
        if model.isDemo { return true }
        return model.keychain.password(for: profile.id) != nil
    }

    private func prettyFingerprint(_ fingerprint: String) -> String {
        stride(from: 0, to: fingerprint.count, by: 4).map { index in
            let start = fingerprint.index(fingerprint.startIndex, offsetBy: index)
            let end = fingerprint.index(start, offsetBy: 4, limitedBy: fingerprint.endIndex) ?? fingerprint.endIndex
            return String(fingerprint[start..<end]).uppercased()
        }.joined(separator: " ")
    }

    private func probeCertificate() {
        isProbingCertificate = true
        Task {
            defer { isProbingCertificate = false }
            do {
                let info = try await model.probeCertificate(for: profile)
                if let pinned = profile.serverCertificateSHA256,
                    pinned.caseInsensitiveCompare(info.fingerprintSHA256) == .orderedSame
                {
                    model.showToastMessage(
                        t("服务器证书与固定指纹一致", "Certificate matches the pinned fingerprint"), kind: .success)
                    return
                }
                probedCertificate = info
                showTrustDialog = true
            } catch {
                model.showAlert(t("证书验证失败", "Certificate verification failed"), error.localizedDescription)
            }
        }
    }
}

struct ConnectionStatusCard: View {
    let profile: VPNProfile
    let state: VPNConnectionState
    let connectedAt: Date?
    let rate: TrafficRate?
    let onConnect: () -> Void
    let onDisconnect: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Theme.gradient(for: state))
                .shadow(color: Color.black.opacity(0.16), radius: 16, x: 0, y: 8)

            decoration

            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 9) {
                        ZStack {
                            Circle()
                                .fill(Color.white.opacity(0.14))
                                .frame(width: 36, height: 36)
                            Image(systemName: iconName)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        Text(Theme.stateTitle(state))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.95))
                        if state.isConnected {
                            LiveDurationView(start: connectedAt ?? Date())
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(headline)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(subheadline)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(2)
                    }

                    if case .failed(let message) = state {
                        Text(message)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(2)
                            .frame(maxWidth: 480, alignment: .leading)
                    }

                    if state.isBusy {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .tint(.white)
                            .frame(maxWidth: 240)
                    }
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 10) {
                    actionButton
                    if state.info != nil, state.isConnected {
                        trafficStats()
                    } else if case .failed = state {
                        Button(t("重试", "Retry"), action: onConnect)
                            .buttonStyle(WhiteOutlineButtonStyle())
                    }
                }
            }
            .padding(22)
        }
        .frame(minHeight: 190)
    }

    private var actionButton: some View {
        Group {
            if state.isConnected {
                Button(action: onDisconnect) {
                    Label(t("断开连接", "Disconnect"), systemImage: "stop.fill")
                }
                .buttonStyle(WhiteOutlineButtonStyle())
            } else if state.isBusy {
                Button(action: onDisconnect) {
                    Label(t("取消", "Cancel"), systemImage: "xmark")
                }
                .buttonStyle(WhiteOutlineButtonStyle())
            } else {
                Button(action: onConnect) {
                    Label(t("立即连接", "Connect Now"), systemImage: "bolt.fill")
                }
                .buttonStyle(WhiteFillButtonStyle())
            }
        }
    }

    private func trafficStats() -> some View {
        HStack(spacing: 18) {
            stat(
                icon: "arrow.up",
                value: (rate?.uploadBytesPerSecond ?? 0).byteRateString,
                label: t("上传", "Up"))
            stat(
                icon: "arrow.down",
                value: (rate?.downloadBytesPerSecond ?? 0).byteRateString,
                label: t("下载", "Down"))
        }
        .padding(.top, 2)
    }

    private func stat(icon: String, value: String, label: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .bold))
                Text(value)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
            }
            .foregroundStyle(.white.opacity(0.95))
            Text(label)
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.55))
        }
    }

    private var decoration: some View {
        GeometryReader { proxy in
            ZStack {
                Circle()
                    .fill(Theme.accentBright.opacity(0.10))
                    .frame(width: 260, height: 260)
                    .offset(x: proxy.size.width - 150, y: -110)
                Circle()
                    .strokeBorder(Theme.accentBright.opacity(0.28), lineWidth: 1.5)
                    .frame(width: 180, height: 180)
                    .offset(x: proxy.size.width - 90, y: 60)
                Circle()
                    .strokeBorder(Theme.indigo.opacity(0.30), lineWidth: 1.5)
                    .frame(width: 230, height: 230)
                    .offset(x: proxy.size.width - 135, y: -25)
            }
        }
        .clipped()
        .allowsHitTesting(false)
    }

    private var iconName: String {
        switch state {
        case .connected: return "checkmark.shield.fill"
        case .failed: return "exclamationmark.shield.fill"
        case .connecting, .preparing: return "antenna.radiowaves.left.and.right"
        case .disconnecting: return "stop.circle"
        case .disconnected: return "shield"
        }
    }

    private var headline: String {
        switch state {
        case .connected:
            return t("VPN 连接已建立", "VPN session established")
        case .connecting:
            return t("正在建立安全隧道…", "Establishing secure tunnel…")
        case .preparing:
            return t("正在准备连接…", "Preparing connection…")
        case .disconnecting:
            return t("正在断开连接…", "Disconnecting…")
        case .failed:
            return t("无法建立连接", "Connection failed")
        case .disconnected:
            return t("随时可以连接", "Ready to connect")
        }
    }

    private var subheadline: String {
        if let info = state.info, state.isConnected {
            let server = info.serverName ?? profile.host
            let encryption = info.encryption ?? t("SSL 加密", "SSL encrypted")
            return "\(server) · \(profile.hub) · \(encryption)"
        }
        return "\(profile.username) · \(profile.displayAddress) · \(profile.hub)"
    }
}

struct TrustCertificatePrompt: View {
    @EnvironmentObject private var model: AppModel
    let pending: PendingTrustContext

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("首次连接：确认服务器证书", "First connection: verify the server certificate"))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                    Text(pending.profileName)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }

            Text(
                t(
                    "请在发送密码前与服务端管理员核对下面的 SHA-256 指纹：",
                    "Compare the SHA-256 fingerprint below with your server administrator before the password is sent:")
            )
            .font(.system(size: 12))
            .fixedSize(horizontal: false, vertical: true)

            Text(pending.certificate.formattedFingerprint)
                .font(.system(size: 11.5, design: .monospaced))
                .textSelection(.enabled)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )

            if !pending.certificate.subject.isEmpty {
                Text(t("证书主题：\(pending.certificate.subject)", "Certificate subject: \(pending.certificate.subject)"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Text(
                t(
                    "只有在你确认指纹可信后才会保存并开始连接；取消不会发送密码。",
                    "The fingerprint is saved and the connection starts only after you confirm it. Cancelling sends no password."
                )
            )
            .font(.system(size: 10.5))
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button(t("取消", "Cancel")) {
                    model.cancelPendingTrust()
                }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(HoverButtonStyle())

                Button(t("信任并连接", "Trust and Connect")) {
                    model.confirmPendingTrust()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(HoverButtonStyle(prominent: true))
            }
        }
        .padding(24)
        .frame(width: 520)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct TrafficMetric: View {
    let icon: String
    let tint: Color
    let title: String
    let value: String
    let detail: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                if let detail {
                    Text(detail)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }
}

struct LiveDurationView: View {
    let start: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(formatDuration(context.date.timeIntervalSince(start)))
        }
    }

    private func formatDuration(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

struct WhiteOutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(Color.white.opacity(configuration.isPressed ? 0.20 : 0.12))
            )
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
    }
}

struct WhiteFillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(Theme.accentDark)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(Color.white.opacity(configuration.isPressed ? 0.85 : 1))
            )
    }
}
