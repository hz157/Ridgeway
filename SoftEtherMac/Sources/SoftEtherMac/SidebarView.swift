import SoftEtherCore
import SwiftUI

struct SidebarView: View {
    @EnvironmentObject private var model: AppModel
    @Binding var searchText: String
    @State private var pendingDeletion: VPNProfile?

    private var filteredProfiles: [VPNProfile] {
        guard !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return model.profiles
        }
        let query = searchText.lowercased()
        return model.profiles.filter {
            $0.name.lowercased().contains(query)
                || $0.host.lowercased().contains(query)
                || $0.username.lowercased().contains(query)
                || $0.hub.lowercased().contains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            searchField
            profileList
            Divider().opacity(0.6)
            backendFooter
        }
        .background(.thinMaterial)
        .navigationSplitViewColumnWidth(min: 230, ideal: 250, max: 310)
        .confirmationDialog(
            t("删除“\(pendingDeletion?.name ?? "")”？", "Delete “\(pendingDeletion?.name ?? "")”?"),
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ),
            presenting: pendingDeletion
        ) { profile in
            Button(t("删除", "Delete"), role: .destructive) {
                model.delete(profile)
                pendingDeletion = nil
            }
            Button(t("取消", "Cancel"), role: .cancel) {
                pendingDeletion = nil
            }
        } message: { _ in
            Text(
                t(
                    "本地配置、钥匙串密码和 VPN Client 服务中的账户都会被删除。",
                    "The local profile, keychain password and VPN Client account will be removed."))
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            SoftEtherMark(size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text("Ridgeway")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                Text(t("越岭 · macOS 客户端", "macOS Client"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                model.beginNewProfile()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.primary.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help(t("新建连接", "New connection"))
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(t("搜索连接", "Search"), text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var profileList: some View {
        List(selection: $model.selection) {
            if !filteredProfiles.isEmpty {
                Section {
                    ForEach(filteredProfiles) { profile in
                        SidebarRow(profile: profile)
                            .tag(profile.id)
                            .contextMenu {
                                Button {
                                    model.toggleConnection(profile.id)
                                } label: {
                                    Label(
                                        model.state(for: profile).isConnected
                                            ? t("断开", "Disconnect")
                                            : t("连接", "Connect"),
                                        systemImage: model.state(for: profile).isConnected
                                            ? "bolt.slash"
                                            : "bolt.fill"
                                    )
                                }
                                Divider()
                                Button {
                                    model.beginEdit(profile)
                                } label: {
                                    Label(t("编辑", "Edit"), systemImage: "pencil")
                                }
                                Button {
                                    model.duplicate(profile)
                                } label: {
                                    Label(t("创建副本", "Duplicate"), systemImage: "plus.square.on.square")
                                }
                                Divider()
                                Button(role: .destructive) {
                                    pendingDeletion = profile
                                } label: {
                                    Label(t("删除", "Delete"), systemImage: "trash")
                                }
                            }
                    }
                } header: {
                    HStack {
                        Text(t("连接", "CONNECTIONS"))
                        Spacer()
                        Text("\(model.profiles.count)")
                            .foregroundStyle(.tertiary)
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                }
            } else if !searchText.isEmpty {
                Text(t("没有匹配的连接", "No matches"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }

    private var backendFooter: some View {
        Button {
            model.showSettings = true
        } label: {
            HStack(spacing: 9) {
                Circle()
                    .fill(backendColor)
                    .frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(
                        model.availability.isReady
                            ? t("后端已就绪", "Backend ready")
                            : t("后端未就绪", "Backend unavailable")
                    )
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.primary)
                    Text(
                        model.availability.isReady
                            ? (model.availability.engine == .secon
                                ? t("内置 arm64 连接引擎可用", "Built-in arm64 engine ready")
                                : t("SoftEther VPN Client 服务可用", "SoftEther VPN Client ready"))
                            : model.availability.summary
                    )
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                Spacer()
                Image(systemName: "gearshape")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(t("后端设置", "Backend settings"))
    }

    private var backendColor: Color {
        switch model.availability.state {
        case .ready: return Theme.connected
        case .serviceStopped: return Theme.warning
        case .executableMissing, .error: return Theme.danger
        }
    }
}

struct SidebarRow: View {
    @EnvironmentObject private var model: AppModel
    let profile: VPNProfile

    var body: some View {
        let state = model.state(for: profile)
        HStack(spacing: 9) {
            AvatarView(profile: profile, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.name)
                    .font(.system(size: 12.8, weight: .semibold))
                    .lineLimit(1)
                Text(profile.displayAddress)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            StatusDot(state: state, size: 8)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}

struct WelcomeView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 26) {
            Spacer()

            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(0.08))
                    .frame(width: 172, height: 172)
                Circle()
                    .fill(Theme.accent.opacity(0.06))
                    .frame(width: 126, height: 126)
                SoftEtherMark(size: 74)
            }

            VStack(spacing: 5) {
                Text(Brand.localizedName(for: L10n.current))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Text(Brand.tagline(for: L10n.current))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }

            VStack(spacing: 8) {
                Text(
                    model.profiles.isEmpty
                        ? t("连接你的第一个 SoftEther VPN", "Connect your first SoftEther VPN")
                        : t("选择一个连接", "Select a connection")
                )
                .font(.system(size: 25, weight: .bold, design: .rounded))
                Text(
                    model.profiles.isEmpty
                        ? t(
                            "配置服务器、虚拟 Hub 和登录信息，然后一键连接。",
                            "Configure a server, virtual hub and credentials, then connect with one click.")
                        : t(
                            "从左侧列表选择一个连接以查看状态和设置。",
                            "Choose a connection from the sidebar to see its status and settings.")
                )
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            }

            if model.profiles.isEmpty {
                HStack(spacing: 10) {
                    Button {
                        model.beginNewProfile()
                    } label: {
                        Label(t("新建连接", "New Connection"), systemImage: "plus")
                    }
                    .buttonStyle(HoverButtonStyle(prominent: true))

                    Button {
                        model.showImportPicker = true
                    } label: {
                        Label(t("导入配置", "Import Profiles"), systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(HoverButtonStyle())
                }

                backendHint
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: [Color(nsColor: .windowBackgroundColor), Theme.accent.opacity(0.035)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var backendHint: some View {
        HStack(spacing: 10) {
            Image(systemName: model.availability.isReady ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(model.availability.isReady ? Theme.connected : Theme.warning)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.availability.summary)
                    .font(.system(size: 11.5, weight: .semibold))
                Text(
                    t(
                        "连接 VPN 需要 SoftEther VPN Client 服务；修改密码不需要。",
                        "VPN connections need the SoftEther VPN Client service; password changes do not.")
                )
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            }
            if !model.availability.isReady {
                Button(t("检测", "Check")) {
                    Task { await model.checkBackend(showToast: true) }
                }
                .buttonStyle(HoverButtonStyle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }
}
