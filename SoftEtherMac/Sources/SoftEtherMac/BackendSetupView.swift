import AppKit
import SoftEtherCore
import SwiftUI

struct BackendSetupView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 13) {
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(0.12))
                        .frame(width: 44, height: 44)
                    Image(systemName: "wrench.and.screwdriver.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("配置 VPN 后端", "Set Up the VPN Backend"))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Text(t("连接功能需要 SoftEther VPN Client", "Connections require the SoftEther VPN Client"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                StatusDot(
                    state: model.availability.isReady ? .connected(.init()) : .disconnected,
                    size: 9
                )
            }
            .padding(20)

            Divider().opacity(0.6)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(
                        t(
                            "Ridgeway 不内置 SoftEther 二进制文件。建立 VPN 连接前，需要在本机运行 SoftEther VPN Client 服务，并让应用找到 vpncmd。",
                            "Ridgeway does not bundle SoftEther binaries. To connect, run the SoftEther VPN Client service on this Mac and let the app find vpncmd."
                        )
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 12) {
                        step(
                            1,
                            t(
                                "下载并安装 SoftEther VPN Client",
                                "Download and install the SoftEther VPN Client"))
                        step(
                            2,
                            t(
                                "启动服务：sudo vpnclient start",
                                "Start the service: sudo vpnclient start"))
                        step(
                            3,
                            t(
                                "在应用中选择 vpncmd，或让它自动检测",
                                "Choose vpncmd in the app, or let it auto-detect"))
                    }

                    if model.availability.isReady {
                        Label(t("后端已就绪", "Backend is ready"), systemImage: "checkmark.seal.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.connected)
                    }

                    HStack(spacing: 9) {
                        Button {
                            model.openSoftEtherDownloadPage()
                        } label: {
                            Label(t("打开下载页面", "Open Download Page"), systemImage: "arrow.down.circle")
                        }
                        .buttonStyle(HoverButtonStyle(prominent: true))

                        Button {
                            chooseVPNCmd()
                        } label: {
                            Label(t("选择 vpncmd…", "Choose vpncmd…"), systemImage: "folder")
                        }
                        .buttonStyle(HoverButtonStyle())

                        Button {
                            Task { await model.checkBackend(showToast: true) }
                        } label: {
                            if model.isCheckingBackend {
                                ProgressView().controlSize(.small)
                            } else {
                                Label(t("重新检测", "Check Again"), systemImage: "arrow.clockwise")
                            }
                        }
                        .buttonStyle(HoverButtonStyle())
                        .disabled(model.isCheckingBackend)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Label(t("重要提示", "Important"), systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Theme.warning)
                        Text(
                            t(
                                "官方 macOS 客户端是较旧的 Intel 构建，新版 macOS 可能无法创建 TAP 虚拟网卡。修改服务器密码不依赖此服务。",
                                "The official macOS client is an older Intel build, and recent macOS versions may not create its TAP adapter. Changing the server password does not require this service."
                            )
                        )
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(11)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.warning.opacity(0.07))
                    )
                }
                .padding(20)
            }

            Divider().opacity(0.6)
            HStack {
                Spacer()
                Button(t("关闭", "Close")) {
                    model.showBackendSetup = false
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(HoverButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 560, height: 460)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Theme.accent))
            Text(text)
                .font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)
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
