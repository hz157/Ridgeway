import Foundation
import Testing

@testable import SoftEtherCore

struct SeconTests {
    @Test func parseConnectedStatus() throws {
        let output = """
            Name:        sm-11111111
            Mode:        nic
            Server:      vpn.example.com:443
            Hub / user:  VPN / alice
            State:       connected (2026-12-14 23:00:00)
            Session:     S-1
            Interface:   utun8
            Address:     10.20.0.50/24
            Gateway:     10.20.0.1
            DNS:         10.20.0.1, 1.1.1.1
            Received:    2048 bytes (12 packets)
            Sent:        1024 bytes (6 packets)
            """
        let info = try #require(SeconStatusParser.parse(output))
        #expect(SeconStatusParser.isConnected(info))
        #expect(info.serverName == "vpn.example.com:443")
        #expect(info.clientIP == "10.20.0.50/24")
        #expect(info.defaultGateway == "10.20.0.1")
        #expect(info.dnsServers == ["10.20.0.1", "1.1.1.1"])
        #expect(info.downloadBytes == 2048)
        #expect(info.uploadBytes == 1024)
        #expect(info.sessionName == "S-1")
    }

    @Test func parseDisconnectedStatus() throws {
        let output = """
            Name:        sm-11111111
            Mode:        nic
            Server:      vpn.example.com:443
            Hub / user:  VPN / alice
            State:       disconnected (2026-12-14 23:00:00)
            """
        let info = try #require(SeconStatusParser.parse(output))
        #expect(!SeconStatusParser.isConnected(info))
    }

    @Test func configEscapingAndProfileNames() {
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let profile = VPNProfile(
            id: id,
            name: "Office \"Main\"",
            host: "vpn.example.com",
            port: 443,
            hub: "VPN",
            username: "alice",
            nicName: "VPN",
            serverCertificateSHA256: "AA:BB:CC"
        )
        let config = SeconConfigBuilder.config(
            profiles: [profile],
            passwords: [id: "p\"a\\ss\nword"],
            socket: "/tmp/secon.sock"
        )
        #expect(config.contains("name = \"sm-11111111\""))
        #expect(config.contains("password = \"p\\\"a\\\\ss\\nword\""))
        #expect(config.contains("cert_sha256 = \"aabbcc\""))
        #expect(config.contains("group = \"admin\""))
        // Split tunnel and untouched system DNS by default.
        #expect(config.contains("default_gateway = false"))
        #expect(config.contains("dns = false"))

        var fullTunnel = profile
        fullTunnel.routeAllTraffic = true
        fullTunnel.useVPNDNS = true
        let fullConfig = SeconConfigBuilder.config(
            profiles: [fullTunnel],
            passwords: [:],
            socket: "/tmp/secon.sock"
        )
        #expect(fullConfig.contains("default_gateway = true"))
        #expect(fullConfig.contains("dns = true"))
        #expect(!fullConfig.contains("insecure_skip_verify"))
    }
}
