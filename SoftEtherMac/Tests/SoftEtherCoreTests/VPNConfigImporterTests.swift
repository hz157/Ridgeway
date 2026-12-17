import CryptoKit
import Foundation
import Testing

@testable import SoftEtherCore

struct VPNConfigImporterTests {
    private func sample(hashed: Data, cert: Data, authType: Int = 1) -> Data {
        let text = """
            \u{FEFF}# VPN Client VPN Connection Setting File
            # comment

            declare root
            {
                declare ClientOption
                {
                    string AccountName Office$20Network
                    string Hostname vpn.example.com/hint
                    uint Port 5555
                    uint ProxyType 0
                    string ProxyName $
                    string HubName My$20Hub
                    string DeviceName WAN
                }
                declare ClientAuth
                {
                    uint AuthType \(authType)
                    string Username alice
                    byte HashedPassword \(hashed.base64EncodedString())
                }
                bool StartupAccount true
                bool CheckServerCert false
                byte ServerCert \(cert.base64EncodedString())
            }
            """
        return Data(text.utf8)
    }

    @Test func importsWindowsVPNFile() throws {
        let hashed = Data((0..<20).map { UInt8($0) })
        let cert = Data([0x30, 0x82, 0x01, 0x02, 0x03])
        let imported = try VPNConfigImporter.parse(data: sample(hashed: hashed, cert: cert), filename: "Office.vpn")

        #expect(imported.profileName == "Office Network")
        #expect(imported.host == "vpn.example.com")
        #expect(imported.port == 5555)
        #expect(imported.hub == "My Hub")
        #expect(imported.username == "alice")
        #expect(imported.authType == .password)
        #expect(imported.nicName == "WAN")
        #expect(imported.autoConnect == true)
        #expect(
            imported.credential == StoredCredential.makeHashed(hex: hashed.map { String(format: "%02x", $0) }.joined()))
        #expect(imported.certificateSHA256 == SHA256.hash(data: cert).map { String(format: "%02x", $0) }.joined())
        #expect(!imported.ignoredProxy)
    }

    @Test func importsAnonymousProfile() throws {
        let imported = try VPNConfigImporter.parse(
            data: sample(hashed: Data(), cert: Data([0x01]), authType: 0),
            filename: "Anon.vpn"
        )
        #expect(imported.authType == .anonymous)
        #expect(imported.credential == nil)
        #expect(imported.username == "alice")
    }

    @Test func rejectsUnsupportedAuthTypeAndInvalidFile() {
        let cert = Data([0x01])
        #expect(throws: VPNConfigImportError.unsupportedAuthType(3)) {
            _ = try VPNConfigImporter.parse(
                data: sample(hashed: Data(), cert: cert, authType: 3),
                filename: "cert.vpn"
            )
        }
        #expect(throws: VPNConfigImportError.invalidFile) {
            _ = try VPNConfigImporter.parse(data: Data("not a vpn file".utf8), filename: "bad.vpn")
        }
    }

    @Test func configBuilderEmitsHashedPassword() {
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let profile = VPNProfile(id: id, name: "Office", host: "vpn.example.com", hub: "VPN", username: "alice")
        let hex = String(repeating: "ab", count: 20)
        let config = SeconConfigBuilder.config(
            profiles: [profile],
            passwords: [id: StoredCredential.makeHashed(hex: hex)],
            socket: "/tmp/secon.sock"
        )
        #expect(config.contains("hashed_password = \"\(hex)\""))
        #expect(!config.contains("password = \"$secon-hash$"))
    }
}
