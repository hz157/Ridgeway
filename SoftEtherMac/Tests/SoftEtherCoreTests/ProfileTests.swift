import Foundation
import Testing

@testable import SoftEtherCore

struct ProfileTests {
    @Test func validation() {
        var profile = VPNProfile(name: "A", host: "vpn.example.com", hub: "VPN", username: "alice")
        #expect(profile.validationErrors.isEmpty)

        profile.host = "bad host"
        #expect(profile.validationErrors.contains(.invalidHost))

        profile.host = "vpn.example.com"
        profile.hub = ""
        #expect(profile.validationErrors.contains(.emptyHub))

        profile.hub = "VPN"
        profile.username = "a\nb"
        #expect(profile.validationErrors.contains(.unsafeValue("username")))
    }

    @Test func ipv6ServerArgument() {
        var profile = VPNProfile(host: "2001:db8::1", port: 443)
        #expect(profile.serverArgument == "[2001:db8::1]:443")
        profile.host = "vpn.example.com"
        #expect(profile.serverArgument == "vpn.example.com:443")
    }

    @Test func profileStoreRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SoftEtherMacTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ProfileStore(directory: directory)
        let profile = VPNProfile(name: "Home", host: "home.example.com", username: "bob")
        try store.save([profile])
        let loaded = try store.load()
        #expect(loaded.count == 1)
        #expect(loaded[0].id == profile.id)
        #expect(loaded[0].name == profile.name)
        #expect(abs(loaded[0].createdAt.timeIntervalSince(profile.createdAt)) < 0.01)

        var settings = AppSettings.default
        settings.serviceEndpoint = "localhost"
        store.saveSettings(settings)
        #expect(store.loadSettings() == settings)
    }

    @Test func oldSettingsDefaultToHideDockWhenWindowClosed() throws {
        let decoder = JSONDecoder()
        let old = try decoder.decode(AppSettings.self, from: Data(#"{"pollInterval":2.0}"#.utf8))
        #expect(old.hideDockWhenWindowClosed == true)

        let explicit = try decoder.decode(AppSettings.self, from: Data(#"{"hideDockWhenWindowClosed":false}"#.utf8))
        #expect(explicit.hideDockWhenWindowClosed == false)
    }

    @Test func accountNameIsStableAndShort() {
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let profile = VPNProfile(id: id)
        #expect(profile.accountName == "MacClient-11111111")
        #expect(profile.accountName.utf8.count <= 255)
    }
}
