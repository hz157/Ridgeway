import Foundation
import Testing

@testable import SoftEtherCore

struct BackendTests {
    @Test func connectThroughFakeVPNCmd() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SoftEtherBackendTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let executable = directory.appendingPathComponent("vpncmd")
        try fakeVPNCmd.write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)

        let id = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let profile = VPNProfile(
            id: id,
            name: "Fake",
            host: "vpn.example.com",
            port: 443,
            hub: "VPN",
            username: "alice",
            nicName: "VPN",
            accountName: "MacClient-aaaaaaaa"
        )
        var settings = AppSettings.default
        settings.backendPath = executable.path
        let backend = SoftEtherBackend(settings: settings)

        let availability = await backend.availability()
        #expect(availability.isReady)
        #expect(availability.vpncmdPath == executable.path)

        let info = try await backend.connect(profile: profile, password: "super-secret")
        #expect(SoftEtherBackend.isConnected(info))
        #expect(info.serverName == "vpn.example.com")

        let argsLog = try String(contentsOf: executable.appendingPathExtension("args"), encoding: .utf8)
        #expect(argsLog.contains("AccountConnect"))
        #expect(!argsLog.contains("super-secret"))

        let scriptLog = try String(contentsOf: executable.appendingPathExtension("script"), encoding: .utf8)
        #expect(scriptLog.contains("AccountPasswordSet"))
        #expect(scriptLog.contains("super-secret"))

        try await backend.disconnect(profile: profile)
        let accounts = try await backend.listAccounts()
        #expect(accounts.count == 1)
        #expect(accounts[0].name == profile.accountName)
    }

    private var fakeVPNCmd: String {
        """
        #!/bin/bash
        set -u
        state="${0}.state"
        echo "$*" >> "${0}.args"

        if [[ "$*" == *"VersionGet"* ]]; then
          cat <<'CSV'
        "Product Name","SoftEther VPN Client"
        "Version Information","5.02 Build 5192"
        "Build Information","Build 5192"
        "Process ID","123"
        "OS Type","macOS"
        CSV
          exit 0
        fi

        if [[ "$*" == *"NicList"* ]]; then
          echo '"Virtual Network Adapter Name","Status","MAC Address","Version"'
          if [[ -f "$state.nic" ]]; then
            echo '"VPN","Enabled","5E:00:00:00:00:01","1.0"'
          fi
          exit 0
        fi

        if [[ "$*" == *"NicCreate"* ]]; then
          touch "$state.nic"
          exit 0
        fi

        if [[ "$*" == *"AccountList"* ]]; then
          echo '"VPN Connection Setting Name","Status","Destination VPN Server","Virtual Hub","Virtual Network Adapter"'
          if [[ -f "$state.created" ]]; then
            echo '"MacClient-aaaaaaaa","Connection Completed (Session Established)","vpn.example.com:443 (TCP)","VPN","VPN"'
          fi
          exit 0
        fi

        if [[ "$*" == *"AccountStatusGet"* ]]; then
          if [[ -f "$state.connected" ]]; then
            cat <<'CSV'
        "VPN Connection Setting Name","MacClient-aaaaaaaa"
        "Session Status","Connection Completed (Session Established)"
        "Server Name","vpn.example.com"
        "Port Number","TCP Port 443"
        "Encryption","Enabled (Algorithm: AES128-SHA)"
        "Outgoing Data Size","1.00 MB"
        "Incoming Data Size","2.00 MB"
        CSV
            exit 0
          fi
          echo "The VPN Connection Setting is offline."
          exit 37
        fi

        if [[ "$*" == *"AccountConnect"* ]]; then
          touch "$state.connected"
          exit 0
        fi

        if [[ "$*" == *"AccountDisconnect"* ]]; then
          rm -f "$state.connected"
          exit 0
        fi

        for arg in "$@"; do
          case "$arg" in
            /IN:*)
              file="${arg#/IN:}"
              cat "$file" >> "${0}.script"
              grep -q "AccountCreate" "$file" && touch "$state.created"
              ;;
          esac
        done

        exit 0
        """
    }
}
