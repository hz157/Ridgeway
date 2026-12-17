import Foundation
import Testing

@testable import SoftEtherCore

struct TransferTests {
    private func sampleProfile() -> VPNProfile {
        VPNProfile(
            name: "Office",
            host: "vpn.example.com",
            port: 443,
            hub: "VPN",
            username: "alice",
            authType: .password,
            nicName: "VPN",
            notes: "测试配置"
        )
    }

    @Test func plainExportAndImport() throws {
        let profile = sampleProfile()
        let data = try ProfileTransfer.exportData(
            profiles: [profile],
            passwords: [profile.id: "secret"],
            includePasswords: false,
            passphrase: nil
        )
        let bundle = try ProfileTransfer.importData(data, passphrase: nil)
        #expect(bundle.profiles.count == 1)
        #expect(bundle.profiles[0].id == profile.id)
        #expect(bundle.passwords.isEmpty)
        #expect(!String(decoding: data, as: UTF8.self).contains("secret"))
    }

    @Test func encryptedExportAndImport() throws {
        let profile = sampleProfile()
        let passphrase = "correct horse battery staple"
        let data = try ProfileTransfer.exportData(
            profiles: [profile],
            passwords: [profile.id: "secret"],
            includePasswords: true,
            passphrase: passphrase
        )
        #expect(try ProfileTransfer.inspect(data: data).encrypted)
        let bundle = try ProfileTransfer.importData(data, passphrase: passphrase)
        #expect(bundle.passwords[profile.id] == "secret")
        #expect(bundle.profiles.first?.username == "alice")
    }

    @Test func wrongPassphraseFails() throws {
        let profile = sampleProfile()
        let data = try ProfileTransfer.exportData(
            profiles: [profile],
            passwords: [profile.id: "secret"],
            includePasswords: true,
            passphrase: "right-password"
        )
        #expect(throws: ProfileTransferError.self) {
            _ = try ProfileTransfer.importData(data, passphrase: "wrong-password")
        }
    }

    @Test func passphraseRequired() throws {
        let profile = sampleProfile()
        let data = try ProfileTransfer.exportData(
            profiles: [profile],
            passwords: [profile.id: "secret"],
            includePasswords: true,
            passphrase: "right-password"
        )
        do {
            _ = try ProfileTransfer.importData(data, passphrase: nil)
            Issue.record("Expected passphraseRequired")
        } catch let error as ProfileTransferError {
            #expect(error == .passphraseRequired)
        }
    }

    @Test func weakPassphraseRejected() {
        #expect(throws: ProfileTransferError.self) {
            _ = try ProfileTransfer.exportData(
                profiles: [sampleProfile()],
                passwords: [:],
                includePasswords: true,
                passphrase: "short"
            )
        }
    }
}
