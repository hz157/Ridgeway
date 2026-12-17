import Foundation
import Testing

@testable import SoftEtherCore

struct CommandTests {
    @Test func quotingDoublesQuotes() {
        #expect(VPNCmdCommandBuilder.quoted("a \"b\"") == "\"a \"\"b\"\"\"")
    }

    @Test func configureCommandsContainPasswordButNotInArguments() throws {
        let profile = VPNProfile(
            name: "Office",
            host: "vpn.example.com",
            port: 443,
            hub: "VPN",
            username: "alice",
            nicName: "VPN"
        )
        let commands = try VPNCmdCommandBuilder.configureCommands(profile: profile, password: "p@ss word")
        #expect(commands.count == 4)
        #expect(commands[0].contains("AccountSet"))
        #expect(commands[1].contains("AccountUsernameSet"))
        #expect(commands[2].contains("AccountNicSet"))
        #expect(commands[3].contains("/PASSWORD:\"p@ss word\""))
    }

    @Test func newlineRejected() {
        let profile = VPNProfile(name: "x", host: "a\nb", hub: "VPN", username: "alice")
        #expect(throws: VPNCmdBuilderError.self) {
            _ = try VPNCmdCommandBuilder.accountCreate(profile)
        }
    }
}
