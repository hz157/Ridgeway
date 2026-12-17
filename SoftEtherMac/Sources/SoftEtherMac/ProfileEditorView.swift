import SoftEtherCore
import SwiftUI

struct ProfileEditorView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let context: ProfileEditorContext

    @State private var draft: VPNProfile
    @State private var password = ""
    @State private var hasExistingPassword = false
    @State private var clearPassword = false
    @State private var showPassword = false
    @State private var errorMessage: String?

    init(context: ProfileEditorContext) {
        self.context = context
        _draft = State(initialValue: context.profile)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.6)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    basicSection
                    authenticationSection
                    advancedSection
                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.danger)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Theme.danger.opacity(0.08))
                            )
                    }
                }
                .padding(22)
            }
            Divider().opacity(0.6)
            footer
        }
        .frame(width: 640, height: 700)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            hasExistingPassword = model.keychain.password(for: draft.id) != nil
        }
    }

    private var header: some View {
        HStack(spacing: 13) {
            AvatarView(profile: draft, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(context.isNew ? t("新建连接", "New Connection") : t("编辑连接", "Edit Connection"))
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                Text(t("配置 SoftEther VPN 登录信息", "Configure SoftEther VPN credentials"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            StatusPill(state: model.state(for: draft))
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
    }

    private var basicSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: t("服务器", "SERVER"), subtitle: t("连接目标与虚拟 Hub", "Target server and virtual hub"))

            FormField(label: t("连接名称", "Connection Name")) {
                TextField(t("例如：公司内网", "e.g. Office Network"), text: $draft.name)
                    .textFieldStyle(InputFieldStyle())
            }

            HStack(alignment: .top, spacing: 12) {
                FormField(label: t("服务器地址", "Server Address")) {
                    TextField("vpn.example.com", text: $draft.host)
                        .textFieldStyle(InputFieldStyle())
                        .font(.system(size: 12.5, design: .monospaced))
                }
                FormField(label: t("端口", "Port")) {
                    TextField("443", value: $draft.port, format: .number)
                        .textFieldStyle(InputFieldStyle())
                        .font(.system(size: 12.5, design: .monospaced))
                        .frame(width: 90)
                }
            }

            HStack(alignment: .top, spacing: 12) {
                FormField(label: t("虚拟 Hub", "Virtual Hub")) {
                    TextField("VPN", text: $draft.hub)
                        .textFieldStyle(InputFieldStyle())
                }
                FormField(label: t("虚拟网卡名称", "Virtual Adapter")) {
                    TextField("VPN", text: $draft.nicName)
                        .textFieldStyle(InputFieldStyle())
                }
            }

            Text(
                t(
                    "虚拟网卡由 SoftEther VPN Client 服务创建；连接时会自动检查。",
                    "The adapter is managed by the SoftEther VPN Client service and checked on connect.")
            )
            .font(.system(size: 10.5))
            .foregroundStyle(.tertiary)
        }
    }

    private var authenticationSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: t("登录凭据", "CREDENTIALS"), subtitle: t("保存到 macOS 钥匙串", "Stored in the macOS keychain"))

            Picker(t("认证方式", "Authentication"), selection: $draft.authType) {
                ForEach(VPNAuthType.allCases) { type in
                    Text(type.title).tag(type)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            FormField(label: t("用户名", "User Name")) {
                TextField(t("用户名", "User name"), text: $draft.username)
                    .textFieldStyle(InputFieldStyle())
                    .disabled(draft.authType == .anonymous)
            }

            if draft.authType == .password {
                FormField(label: t("密码", "Password")) {
                    HStack(spacing: 6) {
                        Group {
                            if showPassword {
                                TextField(passwordPlaceholder, text: $password)
                            } else {
                                SecureField(passwordPlaceholder, text: $password)
                            }
                        }
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))

                        Button {
                            showPassword.toggle()
                        } label: {
                            Image(systemName: showPassword ? "eye.slash" : "eye")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)

                        if hasExistingPassword || !password.isEmpty {
                            Button {
                                password = ""
                                clearPassword = true
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(inputBackground)
                }

                Toggle(t("将密码保存到钥匙串", "Save password in the keychain"), isOn: $draft.rememberPassword)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))

                Text(
                    t(
                        "密码只保存在本机钥匙串，不会写入配置文件。导出时可选择是否包含。",
                        "Passwords stay in the local keychain and are never written to the profile file. Export can optionally include them."
                    )
                )
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
            }
        }
    }

    private var advancedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: t("选项", "OPTIONS"))

            Toggle(t("启动时自动连接此配置", "Connect automatically at launch"), isOn: $draft.autoConnect)
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.system(size: 12))

            VStack(alignment: .leading, spacing: 4) {
                Toggle(
                    t("全局模式：所有流量经 VPN", "Full tunnel: route all traffic through the VPN"),
                    isOn: $draft.routeAllTraffic
                )
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.system(size: 12))
                Text(
                    t(
                        "默认关闭：只接入服务器通过 DHCP 推送的路由，不影响本机网络和其他 VPN 客户端。",
                        "Off by default: only routes pushed by the server via DHCP are added, so the local network and other VPN clients keep working."
                    )
                )
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
            }

            VStack(alignment: .leading, spacing: 4) {
                Toggle(t("使用 VPN DNS", "Use VPN DNS"), isOn: $draft.useVPNDNS)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 12))
                Text(
                    t(
                        "默认关闭：不修改系统 DNS。开启后对 DHCP 推送的域名使用 VPN 侧 DNS。",
                        "Off by default: system DNS is left untouched. When enabled, domains from DHCP are resolved with the VPN DNS servers."
                    )
                )
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
            }

            FormField(label: t("备注", "Notes")) {
                TextEditor(text: $draft.notes)
                    .font(.system(size: 12))
                    .scrollContentBackground(.hidden)
                    .frame(height: 64)
                    .padding(6)
                    .background(inputBackground)
            }

            HStack(spacing: 8) {
                Image(systemName: "person.crop.rectangle")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Text(t("VPN Client 账户：\(draft.accountName)", "VPN Client account: \(draft.accountName)"))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if !draft.validationErrors.isEmpty {
                Text(draft.validationErrors.first?.errorDescription ?? "")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else if model.state(for: draft).isConnected {
                Label(t("修改将在下次连接时生效", "Changes apply on the next connection"), systemImage: "info.circle")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(t("取消", "Cancel")) {
                model.editorContext = nil
            }
            .keyboardShortcut(.cancelAction)
            .buttonStyle(HoverButtonStyle())

            Button(t("保存", "Save")) {
                save()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(HoverButtonStyle(prominent: true))
            .disabled(!draft.validationErrors.isEmpty)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
    }

    private var passwordPlaceholder: String {
        if hasExistingPassword { return t("已保存，留空则不修改", "Saved; leave blank to keep") }
        return t("输入密码（可稍后填写）", "Enter password (optional)")
    }

    private var inputBackground: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.primary.opacity(0.045))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }

    private func save() {
        errorMessage = nil
        let shouldClear = clearPassword || draft.authType == .anonymous || !draft.rememberPassword
        do {
            try model.saveProfile(
                draft,
                password: shouldClear ? nil : password,
                clearPassword: shouldClear
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct FormField<Content: View>: View {
    let label: String
    let content: Content

    init(label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
            content
        }
    }
}

struct InputFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .textFieldStyle(.plain)
            .font(.system(size: 12.5))
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }
}
