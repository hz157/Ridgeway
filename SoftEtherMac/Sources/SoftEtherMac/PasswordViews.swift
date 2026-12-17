import SoftEtherCore
import SwiftUI

struct PasswordPromptView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let context: PasswordPromptContext

    @State private var password = ""
    @State private var remember = true
    @State private var showPassword = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(0.12))
                        .frame(width: 42, height: 42)
                    Image(systemName: "key.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("需要登录密码", "Password Required"))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Text(context.profileName)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }

            Text(
                t(
                    "此连接尚未保存密码。输入密码后将立即连接。",
                    "This connection has no saved password. Enter it to connect now.")
            )
            .font(.system(size: 12))
            .foregroundStyle(.secondary)

            HStack {
                Group {
                    if showPassword {
                        TextField(t("密码", "Password"), text: $password)
                    } else {
                        SecureField(t("密码", "Password"), text: $password)
                    }
                }
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .onSubmit(submit)

                Button {
                    showPassword.toggle()
                } label: {
                    Image(systemName: showPassword ? "eye.slash" : "eye")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            Toggle(t("保存到钥匙串", "Save in keychain"), isOn: $remember)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))

            HStack {
                Spacer()
                Button(t("取消", "Cancel")) {
                    model.passwordPrompt = nil
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(HoverButtonStyle())

                Button(t("连接", "Connect")) {
                    submit()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(HoverButtonStyle(prominent: true))
                .disabled(password.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 430)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func submit() {
        guard !password.isEmpty else { return }
        model.submitPassword(password, remember: remember)
        dismiss()
    }
}

struct PasswordChangeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let profile: VPNProfile

    @State private var oldPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var updateSavedPassword = true
    @State private var showOld = false
    @State private var showNew = false
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var trustCandidate: ServerCertificateInfo?
    @State private var success = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.6)

            if success {
                successView
            } else {
                form
            }
        }
        .frame(width: 520, height: success ? 360 : 560)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            if oldPassword.isEmpty,
                let saved = model.keychain.password(for: profile.id),
                !StoredCredential.isHashed(saved)
            {
                oldPassword = saved
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(0.12))
                    .frame(width: 42, height: 42)
                Image(systemName: "key.horizontal.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(t("修改服务器密码", "Change Server Password"))
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                Text("\(profile.username) · \(profile.displayAddress) · \(profile.hub)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isWorking {
                ProgressView().controlSize(.small)
            }
        }
        .padding(20)
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(
                    t(
                        "密码会通过 SoftEther 协议直接提交到服务器，不会经过第三方。服务器管理员可能禁用此功能。",
                        "The password is sent directly to the server using the SoftEther protocol. Server administrators can disable this feature."
                    )
                )
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

                if let saved = model.keychain.password(for: profile.id), StoredCredential.isHashed(saved) {
                    Text(
                        t(
                            "此连接使用从 .vpn 导入的认证凭据，无法还原旧密码，请手动输入。",
                            "This connection uses the credential imported from a .vpn file. The old password cannot be recovered; enter it manually."
                        )
                    )
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }

                if let trustCandidate {
                    trustPanel(trustCandidate)
                }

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

                passwordField(
                    label: t("旧密码", "Old Password"),
                    text: $oldPassword,
                    visible: $showOld,
                    placeholder: t("当前密码", "Current password")
                )

                passwordField(
                    label: t("新密码", "New Password"),
                    text: $newPassword,
                    visible: $showNew,
                    placeholder: t("至少 8 个字符", "At least 8 characters")
                )

                passwordField(
                    label: t("确认新密码", "Confirm New Password"),
                    text: $confirmPassword,
                    visible: $showNew,
                    placeholder: t("再次输入新密码", "Repeat the new password")
                )

                strengthIndicator

                Toggle(
                    t("同时更新钥匙串与 VPN Client 中的密码", "Also update the keychain and VPN Client password"),
                    isOn: $updateSavedPassword
                )
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))

            }
            .padding(20)
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button(t("取消", "Cancel")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(HoverButtonStyle())

                Button(t("修改密码", "Change Password")) {
                    submit()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(HoverButtonStyle(prominent: true))
                .disabled(isWorking || !canSubmit)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(.bar)
        }
    }

    private var successView: some View {
        VStack(spacing: 16) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Theme.connected.opacity(0.12))
                    .frame(width: 76, height: 76)
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(Theme.connected)
            }
            Text(t("密码已成功修改", "Password Changed"))
                .font(.system(size: 20, weight: .bold, design: .rounded))
            Text(t("下次连接请使用新密码。", "Use the new password the next time you connect."))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Button(t("完成", "Done")) {
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(HoverButtonStyle(prominent: true))
            .padding(.top, 4)
            Spacer()
        }
        .padding(24)
    }

    private func passwordField(
        label: String,
        text: Binding<String>,
        visible: Binding<Bool>,
        placeholder: String
    ) -> some View {
        FormField(label: label) {
            HStack {
                Group {
                    if visible.wrappedValue {
                        TextField(placeholder, text: text)
                    } else {
                        SecureField(placeholder, text: text)
                    }
                }
                .textFieldStyle(.plain)
                .font(.system(size: 13))

                Button {
                    visible.wrappedValue.toggle()
                } label: {
                    Image(systemName: visible.wrappedValue ? "eye.slash" : "eye")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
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

    private var strengthIndicator: some View {
        let score = passwordScore(newPassword)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { index in
                    Capsule()
                        .fill(index < score ? strengthColor(score) : Color.primary.opacity(0.08))
                        .frame(height: 4)
                }
            }
            Text(strengthText(score))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private func trustPanel(_ info: ServerCertificateInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(t("首次连接需要验证服务器证书", "Verify the server certificate"), systemImage: "checkmark.seal")
                .font(.system(size: 12, weight: .semibold))
            Text(t("SHA-256 指纹", "SHA-256 fingerprint"))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(info.formattedFingerprint)
                .font(.system(size: 9.5, design: .monospaced))
                .textSelection(.enabled)
                .foregroundStyle(.secondary)
            HStack {
                Button(t("信任并继续", "Trust and Continue")) {
                    model.trustCertificate(profileID: profile.id, info: info)
                    trustCandidate = nil
                    runChange(expectedFingerprint: info.fingerprintSHA256)
                }
                .buttonStyle(HoverButtonStyle(prominent: true))
                Button(t("取消", "Cancel")) {
                    trustCandidate = nil
                }
                .buttonStyle(HoverButtonStyle())
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Theme.warning.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Theme.warning.opacity(0.2), lineWidth: 1)
        )
    }

    private var canSubmit: Bool {
        !oldPassword.isEmpty
            && newPassword.count >= 1
            && newPassword == confirmPassword
            && newPassword != oldPassword
    }

    private func submit() {
        errorMessage = nil
        guard newPassword == confirmPassword else {
            errorMessage = t("两次输入的新密码不一致。", "The new passwords do not match.")
            return
        }
        guard newPassword != oldPassword else {
            errorMessage = t("新密码不能与旧密码相同。", "The new password must differ from the old one.")
            return
        }
        runChange(expectedFingerprint: profile.serverCertificateSHA256)
    }

    private func runChange(expectedFingerprint: String?) {
        guard !isWorking else { return }
        isWorking = true
        errorMessage = nil
        Task {
            defer { isWorking = false }
            do {
                let info = try await model.changeServerPassword(
                    for: profile,
                    oldPassword: oldPassword,
                    newPassword: newPassword,
                    expectedFingerprint: expectedFingerprint
                )
                model.completePasswordChange(
                    profileID: profile.id,
                    newPassword: newPassword,
                    updateSavedPassword: updateSavedPassword,
                    certificate: info
                )
                success = true
            } catch let error as PasswordChangeError {
                switch error {
                case .certificateNotTrusted(let info):
                    trustCandidate = info
                case .certificateMismatch(_, let actual):
                    errorMessage = t(
                        "服务器证书已变化（当前指纹 \(String(actual.fingerprintSHA256.prefix(16)))…）。为安全起见已中止。请先到连接设置中重新验证证书。",
                        "The server certificate changed (current fingerprint \(String(actual.fingerprintSHA256.prefix(16)))…). Aborted for safety. Verify the certificate in the connection settings first."
                    )
                default:
                    errorMessage = error.localizedDescription
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func passwordScore(_ password: String) -> Int {
        guard !password.isEmpty else { return 0 }
        var score = 0
        if password.count >= 8 { score += 1 }
        if password.count >= 12 { score += 1 }
        if password.rangeOfCharacter(from: .uppercaseLetters) != nil,
            password.rangeOfCharacter(from: .lowercaseLetters) != nil
        {
            score += 1
        }
        if password.rangeOfCharacter(from: .decimalDigits) != nil,
            password.rangeOfCharacter(from: .punctuationCharacters.union(.symbols)) != nil
        {
            score += 1
        }
        return max(1, min(4, score))
    }

    private func strengthColor(_ score: Int) -> Color {
        switch score {
        case 1: return Theme.danger
        case 2: return Theme.warning
        case 3: return Color(red: 0.35, green: 0.68, blue: 0.30)
        default: return Theme.connected
        }
    }

    private func strengthText(_ score: Int) -> String {
        switch score {
        case 0: return t("请输入新密码", "Enter a new password")
        case 1: return t("强度：弱", "Strength: weak")
        case 2: return t("强度：一般", "Strength: fair")
        case 3: return t("强度：较强", "Strength: good")
        default: return t("强度：强", "Strength: strong")
        }
    }
}
