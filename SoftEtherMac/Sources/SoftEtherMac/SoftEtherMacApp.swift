import AppKit
import SoftEtherCore
import SwiftUI

@main
struct SoftEtherMacApp: App {
    @StateObject private var model = AppModel()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup(id: "main") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 980, minHeight: 640)
        }
        .defaultSize(width: 1180, height: 760)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(t("新建连接", "New Connection")) {
                    model.beginNewProfile()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button(t("导入配置…", "Import Profiles…")) {
                    model.showImportPicker = true
                }
                .keyboardShortcut("o", modifiers: .command)

                Button(t("导出配置…", "Export Profiles…")) {
                    model.showExportSheet = true
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(model.profiles.isEmpty)
            }

            CommandMenu(t("连接", "Connection")) {
                Button(t("连接", "Connect")) {
                    if let id = model.selection { model.connect(id) }
                }
                .disabled(model.selection == nil)

                Button(t("断开", "Disconnect")) {
                    if let id = model.selection { model.disconnect(id) }
                }
                .disabled(model.selection == nil)

                Divider()

                Button(t("修改服务器密码…", "Change Server Password…")) {
                    model.showPasswordChange = true
                }
                .disabled(model.selectedProfile == nil || model.selectedProfile?.authType == .anonymous)

                Button(t("检测后端服务", "Check Backend")) {
                    Task { await model.checkBackend(showToast: true) }
                }
            }

            CommandGroup(replacing: .appSettings) {
                Button(t("设置…", "Settings…")) {
                    model.showSettings = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }

        MenuBarExtra {
            MenuBarContent(model: model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.menu)
    }
}

extension Notification.Name {
    static let softEtherShowMainWindow = Notification.Name("SoftEtherMac.showMainWindow")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !flag else { return true }
        _ = sender.setActivationPolicy(.regular)
        NotificationCenter.default.post(name: .softEtherShowMainWindow, object: nil)
        return true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--snapshot") else { return }
        let path =
            arguments
            .first(where: { $0.hasPrefix("--snapshot-path=") })
            .map { String($0.dropFirst("--snapshot-path=".count)) }
            ?? "/tmp/RidgewayVPN-snapshot.png"
        let delay =
            arguments
            .first(where: { $0.hasPrefix("--snapshot-delay=") })
            .flatMap { Double($0.dropFirst("--snapshot-delay=".count)) }
            ?? 2.0

        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            let mainWindow =
                NSApp.keyWindow
                ?? NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil })
            let target = mainWindow?.attachedSheet ?? mainWindow
            guard let target,
                let view = target.contentView,
                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else {
                exit(1)
            }
            view.cacheDisplay(in: view.bounds, to: rep)
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: URL(fileURLWithPath: path))
                print("Snapshot written to \(path)")
            }
            exit(0)
        }
    }
}

struct MenuBarLabel: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        // MenuBarExtra renders its label as a template status item. A full-color
        // resizable NSImage is not constrained by the menu bar and can expand to
        // a huge clipped icon when the window opens, so use an SF Symbol here.
        Image(systemName: model.anyConnected ? "shield.lefthalf.filled" : "shield")
            .renderingMode(.template)
            .onReceive(NotificationCenter.default.publisher(for: .softEtherShowMainWindow)) { _ in
                showSoftEtherMainWindow(openWindow: openWindow)
            }
    }
}

private func showSoftEtherMainWindow(openWindow: OpenWindowAction) {
    _ = NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
    openWindow(id: "main")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
        NSApp.windows.first(where: { $0.canBecomeMain && !$0.isSheet })?.makeKeyAndOrderFront(nil)
    }
}

struct MenuBarContent: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if model.profiles.isEmpty {
            Text(t("暂无连接", "No connections"))
        } else {
            ForEach(model.profiles) { profile in
                Button {
                    model.toggleConnection(profile.id)
                } label: {
                    HStack {
                        Text(profile.name)
                        Spacer()
                        Text(Theme.stateTitle(model.state(for: profile)))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }

        Divider()

        Button(t("打开 Ridgeway", "Open Ridgeway")) {
            showSoftEtherMainWindow(openWindow: openWindow)
        }

        Button(t("设置…", "Settings…")) {
            model.showSettings = true
            showSoftEtherMainWindow(openWindow: openWindow)
        }

        Divider()

        Button(t("退出", "Quit")) {
            NSApp.terminate(nil)
        }
    }
}
