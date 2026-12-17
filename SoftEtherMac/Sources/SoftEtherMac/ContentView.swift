import AppKit
import SoftEtherCore
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let softEtherProfiles = UTType(
        exportedAs: "com.softether.mac.client.profiles",
        conformingTo: .json
    )
    static let softEtherVPN = UTType(
        importedAs: "com.softether.vpn.configuration",
        conformingTo: .data
    )
}

struct ProfileExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.softEtherProfiles] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var searchText = ""
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var exportDocument: ProfileExportDocument?
    @State private var showExporter = false

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(searchText: $searchText)
        } detail: {
            ZStack {
                if let profile = model.selectedProfile {
                    ProfileDetailView(profile: profile)
                } else {
                    WelcomeView()
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .id(model.languageRevision)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button {
                    model.beginNewProfile()
                } label: {
                    Label(t("新建连接", "New Connection"), systemImage: "plus")
                }
                .help(t("新建连接 (⌘N)", "New connection (⌘N)"))
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    model.showImportPicker = true
                } label: {
                    Label(t("导入", "Import"), systemImage: "square.and.arrow.down")
                }
                .help(t("导入配置", "Import profiles"))

                Button {
                    model.showExportSheet = true
                } label: {
                    Label(t("导出", "Export"), systemImage: "square.and.arrow.up")
                }
                .disabled(model.profiles.isEmpty)
                .help(t("导出配置", "Export profiles"))

                Button {
                    model.showLogs = true
                } label: {
                    Label(t("日志", "Logs"), systemImage: "text.alignleft")
                }
                .help(t("操作日志", "Operation log"))
            }
        }
        .overlay(alignment: .top) {
            if let toast = model.toast {
                ToastView(toast: toast)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(10)
            }
        }
        .sheet(item: $model.editorContext) { context in
            ProfileEditorView(context: context)
                .environmentObject(model)
        }
        .sheet(item: $model.passwordPrompt) { context in
            PasswordPromptView(context: context)
                .environmentObject(model)
        }
        .onOpenURL { url in
            model.beginImport(url: url)
        }
        .sheet(item: $model.pendingTrust) { pending in
            TrustCertificatePrompt(pending: pending)
                .environmentObject(model)
        }
        .sheet(item: $model.pendingImport) { pending in
            ImportPassphraseView(pending: pending)
                .environmentObject(model)
        }
        .sheet(isPresented: $model.showExportSheet) {
            ExportProfilesView()
                .environmentObject(model)
        }
        .sheet(isPresented: $model.showPasswordChange) {
            if let profile = model.selectedProfile {
                PasswordChangeView(profile: profile)
                    .environmentObject(model)
            }
        }
        .sheet(isPresented: $model.showLogs) {
            LogView()
                .environmentObject(model)
        }
        .sheet(isPresented: $model.showSettings) {
            SettingsView()
                .environmentObject(model)
        }
        .sheet(isPresented: $model.showBackendSetup) {
            BackendSetupView()
                .environmentObject(model)
        }
        .fileImporter(
            isPresented: $model.showImportPicker,
            allowedContentTypes: [.softEtherProfiles, .softEtherVPN, .json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { model.beginImport(url: url) }
            case .failure(let error):
                if (error as NSError).code == NSUserCancelledError { return }
                model.showAlert(t("无法打开文件", "Could not open file"), error.localizedDescription)
            }
        }
        .alert(item: $model.alert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text(t("好", "OK")))
            )
        }
        .onAppear {
            _ = NSApp.setActivationPolicy(.regular)
        }
        .onDisappear {
            guard model.settings.hideDockWhenWindowClosed else { return }
            // Let the window finish closing before switching to a menu-bar-only app.
            DispatchQueue.main.async {
                _ = NSApp.setActivationPolicy(.accessory)
            }
        }
    }
}
