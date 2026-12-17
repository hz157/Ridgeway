import AppKit
import SoftEtherCore
import SwiftUI
import UniformTypeIdentifiers

struct ExportProfilesView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    enum Scope: String, CaseIterable, Identifiable {
        case all
        case current

        var id: String { rawValue }
    }

    @State private var scope: Scope = .all
    @State private var includePasswords = false
    @State private var passphrase = ""
    @State private var confirmPassphrase = ""
    @State private var errorMessage: String?
    @State private var document: ProfileExportDocument?
    @State private var showExporter = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(0.12))
                        .frame(width: 42, height: 42)
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("导出连接配置", "Export Profiles"))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Text(t("生成可导入的 .seclient 文件", "Create a portable .seclient file"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(20)

            Divider().opacity(0.6)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    FormField(label: t("导出范围", "Scope")) {
                        Picker("", selection: $scope) {
                            Text(t("全部连接（\(model.profiles.count)）", "All connections (\(model.profiles.count))"))
                                .tag(Scope.all)
                            Text(t("仅当前连接", "Current connection only"))
                                .tag(Scope.current)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }

                    Toggle(isOn: $includePasswords) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t("包含密码", "Include passwords"))
                                .font(.system(size: 12.5, weight: .medium))
                            Text(
                                t(
                                    "使用口令加密（AES-256-GCM + PBKDF2）",
                                    "Encrypted with a passphrase (AES-256-GCM + PBKDF2)")
                            )
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)

                    if includePasswords {
                        FormField(label: t("加密口令", "Passphrase")) {
                            SecureField(t("至少 8 个字符", "At least 8 characters"), text: $passphrase)
                                .textFieldStyle(InputFieldStyle())
                        }
                        FormField(label: t("确认口令", "Confirm Passphrase")) {
                            SecureField(t("再次输入", "Repeat"), text: $confirmPassphrase)
                                .textFieldStyle(InputFieldStyle())
                        }
                        Label(
                            t(
                                "没有口令无法恢复密码。请妥善保管。",
                                "Without the passphrase the passwords cannot be recovered."),
                            systemImage: "lock.shield"
                        )
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    } else {
                        Label(
                            t(
                                "配置文件不包含密码。导入后首次连接时需要输入。",
                                "The file will not contain passwords. You will be asked on first connect after import."),
                            systemImage: "info.circle"
                        )
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    }

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.danger)
                    }
                }
                .padding(20)
            }

            Divider().opacity(0.6)
            HStack {
                Spacer()
                Button(t("取消", "Cancel")) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(HoverButtonStyle())

                Button(t("导出…", "Export…")) {
                    prepareExport()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(HoverButtonStyle(prominent: true))
                .disabled(model.profiles.isEmpty || (scope == .current && model.selectedProfile == nil))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 500)
        .frame(minHeight: 430)
        .background(Color(nsColor: .windowBackgroundColor))
        .fileExporter(
            isPresented: $showExporter,
            document: document,
            contentType: .softEtherProfiles,
            defaultFilename: "Ridgeway-Profiles.seclient"
        ) { result in
            switch result {
            case .success:
                model.showToastMessage(t("配置已导出", "Profiles exported"), kind: .success)
                model.appendLog(.success, t("已导出连接配置", "Profiles exported"))
                dismiss()
            case .failure(let error):
                if (error as NSError).code == NSUserCancelledError { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func prepareExport() {
        errorMessage = nil
        if includePasswords {
            guard passphrase.count >= 8 else {
                errorMessage = t("加密口令至少需要 8 个字符。", "The passphrase must be at least 8 characters.")
                return
            }
            guard passphrase == confirmPassphrase else {
                errorMessage = t("两次输入的口令不一致。", "The passphrases do not match.")
                return
            }
        }

        let ids: [UUID]
        switch scope {
        case .all:
            ids = model.profiles.map(\.id)
        case .current:
            guard let selected = model.selectedProfile else {
                errorMessage = t("请先选择一个连接。", "Select a connection first.")
                return
            }
            ids = [selected.id]
        }

        do {
            let data = try model.exportData(
                profileIDs: ids,
                includePasswords: includePasswords,
                passphrase: includePasswords ? passphrase : nil
            )
            document = ProfileExportDocument(data: data)
            showExporter = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ImportPassphraseView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let pending: PendingImport

    @State private var passphrase = ""
    @State private var isImporting = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(0.12))
                        .frame(width: 42, height: 42)
                    Image(systemName: "lock.doc")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("加密的配置文件", "Encrypted Profile File"))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Text(pending.filename)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            Text(
                t(
                    "此文件包含密码，请输入导出时设置的口令。",
                    "This file contains passwords. Enter the passphrase used when exporting.")
            )
            .font(.system(size: 12))
            .foregroundStyle(.secondary)

            SecureField(t("加密口令", "Passphrase"), text: $passphrase)
                .textFieldStyle(InputFieldStyle())
                .onSubmit(doImport)

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.danger)
            }

            HStack {
                Spacer()
                Button(t("取消", "Cancel")) {
                    model.pendingImport = nil
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(HoverButtonStyle())

                Button(t("导入", "Import")) {
                    doImport()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(HoverButtonStyle(prominent: true))
                .disabled(passphrase.isEmpty || isImporting)
            }
        }
        .padding(22)
        .frame(width: 450)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func doImport() {
        guard !passphrase.isEmpty else { return }
        isImporting = true
        defer { isImporting = false }
        do {
            _ = try model.importProfiles(data: pending.data, passphrase: passphrase)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
