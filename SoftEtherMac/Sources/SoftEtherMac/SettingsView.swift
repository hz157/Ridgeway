import AppKit
import SoftEtherCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                SoftEtherMark(size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(t("设置", "Settings"))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Text(t("连接、数据与关于", "Connection, data and about"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(t("完成", "Done")) {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(HoverButtonStyle(prominent: true))
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)

            Divider().opacity(0.6)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    backendContent
                    Divider()
                    generalContent
                    Divider()
                    dataContent
                    Divider()
                    aboutContent
                }
                .padding(22)
            }
        }
        .frame(width: 600, height: 640)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Backend

    private var backendContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            statusCard

            HStack {
                Text(t("连接引擎", "Connection Engine"))
                    .font(.system(size: 12))
                Spacer()
                Picker(
                    "",
                    selection: Binding(
                        get: { model.settings.enginePreference },
                        set: { model.selectEngine($0) }
                    )
                ) {
                    Text(t("内置 arm64（推荐）", "Built-in arm64 (recommended)")).tag("auto")
                    Text(t("官方 vpncmd（旧版 macOS）", "Official vpncmd (older macOS)")).tag("vpncmd")
                }
                .labelsHidden()
                .frame(width: 230)
            }

            if model.availability.engine == .secon {
                builtInEngineSection
            } else {
                vpncmdSection
            }

            HStack(spacing: 8) {
                Button {
                    Task { await model.checkBackend(showToast: true) }
                } label: {
                    if model.isCheckingBackend {
                        ProgressView().controlSize(.small)
                    } else {
                        Label(t("检测连接", "Check"), systemImage: "arrow.clockwise")
                    }
                }
                .buttonStyle(HoverButtonStyle())
                .disabled(model.isCheckingBackend)

                if model.availability.engine == .secon || model.availability.vpnclientPath != nil {
                    Button {
                        Task { await model.startBackendService() }
                    } label: {
                        if model.isStartingService {
                            ProgressView().controlSize(.small)
                        } else {
                            Label(t("启动连接服务", "Start Service"), systemImage: "play.fill")
                        }
                    }
                    .buttonStyle(HoverButtonStyle())
                    .disabled(model.isStartingService)
                }

                if model.availability.engine != .secon {
                    Button {
                        model.openSoftEtherDownloadPage()
                    } label: {
                        Label(t("下载 SoftEther", "Download SoftEther"), systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(HoverButtonStyle())
                }
            }

            Text(
                model.availability.engine == .secon
                    ? t(
                        "连接使用随应用打包的 Apple Silicon 用户态引擎（utun），不再需要 TAP 驱动。官方 vpncmd/vpnclient 5.02 也一并打包，可在旧版 macOS 上作为兼容后端使用。修改密码不依赖任何后端。",
                        "Connections use the bundled Apple Silicon userspace engine (utun), so no TAP driver is required. The official vpncmd/vpnclient 5.02 is bundled as a legacy backend and can be used on older macOS versions. Password changes need no backend."
                    )
                    : t(
                        "连接和账户管理使用 SoftEther 官方 vpncmd/vpnclient。密码修改使用内置的 SoftEther 协议实现，不依赖后端服务。",
                        "Connections and account management use the official SoftEther vpncmd/vpnclient. Password changes use the built-in SoftEther protocol implementation and do not require the backend."
                    )
            )
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var builtInEngineSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(
                title: t("内置连接引擎", "BUILT-IN ENGINE"),
                subtitle: t("随 Ridgeway 打包，无需单独下载", "Bundled with Ridgeway; no separate download"))
            if let path = model.availability.vpncmdPath {
                Text(path)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .textSelection(.enabled)
            }
            HStack(spacing: 12) {
                Label("Apple Silicon arm64", systemImage: "cpu")
                Label("utun / userspace L2", systemImage: "network")
                Label("no TAP kext", systemImage: "checkmark.shield")
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)

            Text(
                t(
                    "首次连接会请求管理员授权，以启动负责 utun 和路由配置的系统服务。",
                    "The first connection asks for administrator authorization to start the system service that manages utun and routes."
                )
            )
            .font(.system(size: 10.5))
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var vpncmdSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(
                    title: t("VPNCMD 路径", "VPNCMD PATH"),
                    subtitle: t("留空时自动搜索常见安装位置", "Leave empty to auto-detect common locations"))
                HStack {
                    TextField(
                        t("自动检测", "Auto-detect"),
                        text: Binding(
                            get: { model.settings.backendPath ?? "" },
                            set: { model.settings.backendPath = $0.isEmpty ? nil : $0 }
                        )
                    )
                    .textFieldStyle(InputFieldStyle())
                    .font(.system(size: 11.5, design: .monospaced))

                    Button(t("浏览…", "Browse…")) {
                        chooseVPNCmd()
                    }
                    .buttonStyle(HoverButtonStyle())

                    Button(t("自动", "Auto")) {
                        model.setBackendPath(nil)
                    }
                    .buttonStyle(HoverButtonStyle())
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(
                    title: t("服务地址", "SERVICE ENDPOINT"),
                    subtitle: t(
                        "通常为 localhost；仅支持本机 VPN Client 服务",
                        "Usually localhost; only a local VPN Client service is supported"))
                TextField("localhost", text: $model.settings.serviceEndpoint)
                    .textFieldStyle(InputFieldStyle())
                    .font(.system(size: 12, design: .monospaced))
            }
        }
    }

    private var statusCard: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(statusColor)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.availability.summary)
                    .font(.system(size: 12.5, weight: .semibold))
                if let path = model.availability.vpncmdPath {
                    Text(path)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            if model.availability.isReady {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(Theme.connected)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(statusColor.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(statusColor.opacity(0.15), lineWidth: 1)
        )
    }

    // MARK: - General

    private var generalContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: t("通用", "GENERAL"))
            Toggle(
                t("启动时自动连接已勾选的配置", "Connect profiles marked auto-connect at launch"),
                isOn: $model.settings.autoConnectSavedProfiles
            )
            .toggleStyle(.switch)
            .controlSize(.small)
            .font(.system(size: 12))

            VStack(alignment: .leading, spacing: 4) {
                Toggle(
                    t("关闭窗口后仅在菜单栏显示", "Stay in the menu bar when the window is closed"),
                    isOn: $model.settings.hideDockWhenWindowClosed
                )
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.system(size: 12))
                Text(
                    t(
                        "开启时点击窗口关闭按钮会隐藏 Dock 图标，应用继续在状态栏运行；从状态栏重新打开窗口后恢复 Dock 图标。",
                        "When enabled, closing the window hides the Dock icon and keeps the app in the menu bar; reopening from the menu bar restores the Dock icon."
                    )
                )
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Text(t("状态刷新间隔", "Status refresh interval"))
                    .font(.system(size: 12))
                Spacer()
                Picker("", selection: $model.settings.pollInterval) {
                    Text("1s").tag(1.0)
                    Text("2s").tag(2.0)
                    Text("3s").tag(3.0)
                    Text("5s").tag(5.0)
                    Text("10s").tag(10.0)
                }
                .labelsHidden()
                .frame(width: 100)
            }

            HStack {
                Text(t("语言", "Language"))
                    .font(.system(size: 12))
                Spacer()
                Picker("", selection: $model.settings.languagePreference) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.title).tag(language.rawValue)
                    }
                }
                .labelsHidden()
                .frame(width: 160)
            }

            HStack {
                Text(t("外观", "Appearance"))
                    .font(.system(size: 12))
                Spacer()
                Picker("", selection: $model.settings.appearancePreference) {
                    Text(t("跟随系统", "Follow System")).tag("system")
                    Text(t("浅色", "Light")).tag("light")
                    Text(t("深色", "Dark")).tag("dark")
                }
                .labelsHidden()
                .frame(width: 160)
            }

            Text(
                t(
                    "自动连接只会处理已保存密码的配置；缺少密码时会跳过并在日志中记录。",
                    "Auto-connect only handles profiles with saved passwords; missing passwords are skipped and logged."
                )
            )
            .font(.system(size: 10))
            .foregroundStyle(.tertiary)
        }
    }

    // MARK: - Data

    private var dataContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: t("数据", "DATA"),
                subtitle: t(
                    "配置保存在 Application Support，密码保存在钥匙串", "Profiles in Application Support, passwords in the keychain"))
            HStack(spacing: 8) {
                Button {
                    model.openDataFolder()
                } label: {
                    Label(t("在 Finder 中显示", "Show in Finder"), systemImage: "folder")
                }
                .buttonStyle(HoverButtonStyle())

                Button {
                    model.showLogs = true
                } label: {
                    Label(t("查看操作日志", "Show Logs"), systemImage: "text.alignleft")
                }
                .buttonStyle(HoverButtonStyle())
            }

            HStack(spacing: 8) {
                Button {
                    model.showImportPicker = true
                } label: {
                    Label(t("导入配置…", "Import…"), systemImage: "square.and.arrow.down")
                }
                .buttonStyle(HoverButtonStyle())

                Button {
                    model.showExportSheet = true
                } label: {
                    Label(t("导出配置…", "Export…"), systemImage: "square.and.arrow.up")
                }
                .buttonStyle(HoverButtonStyle())
                .disabled(model.profiles.isEmpty)
            }
        }
    }

    // MARK: - About

    private var aboutContent: some View {
        HStack(alignment: .top, spacing: 14) {
            SoftEtherMark(size: 42)
            VStack(alignment: .leading, spacing: 4) {
                Text("Ridgeway v\(model.appVersion)")
                    .font(.system(size: 13, weight: .semibold))
                Text(Brand.productName)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
                Text(Brand.tagline(for: L10n.current))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.accent)
                Text(
                    t(
                        "基于 SoftEther VPN 开源项目；连接引擎 secon（arm64），官方 vpncmd/vpnclient 5.02 随包提供。",
                        "Based on SoftEther VPN; bundled arm64 secon engine and official vpncmd/vpnclient 5.02.")
                )
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("Ridgeway") {
                        if let url = URL(string: Brand.repositoryURL) {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(HoverButtonStyle())
                    Button("SoftEtherVPN") {
                        if let url = URL(string: "https://github.com/SoftEtherVPN/SoftEtherVPN") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(HoverButtonStyle())
                    Button("secon") {
                        if let url = URL(string: "https://github.com/mikuta0407/secon") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(HoverButtonStyle())
                }
            }
            Spacer()
        }
    }

    private var statusColor: Color {
        switch model.availability.state {
        case .ready: return Theme.connected
        case .serviceStopped: return Theme.warning
        case .executableMissing, .error: return Theme.danger
        }
    }

    private func chooseVPNCmd() {
        let panel = NSOpenPanel()
        panel.title = t("选择 vpncmd", "Choose vpncmd")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        if panel.runModal() == .OK, let url = panel.url {
            model.setBackendPath(url.path)
        }
    }
}
