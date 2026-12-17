import Foundation
import Testing

@testable import SoftEtherCore

struct ParsingTests {
    @Test func csvWithQuotedCommasAndNewlines() {
        let csv = """
            "Name","Value"
            "Server Name","vpn.example.com"
            "Notes","line 1
            line 2, with comma"
            "Quote","a ""quoted"" word"
            """
        let rows = CSVParser.parse(csv)
        #expect(rows.count == 4)
        #expect(rows[2][1] == "line 1\nline 2, with comma")
        #expect(rows[3][1] == "a \"quoted\" word")
    }

    @Test func statusParsing() throws {
        let csv = """
            "VPN Connection Setting Name","Office"
            "Session Status","Connection Completed (Session Established)"
            "Session Name","S-1"
            "Server Name","vpn.example.com"
            "Port Number","TCP Port 443"
            "Encryption","Enabled (Algorithm: AES128-SHA)"
            "Outgoing Data Size","1.50 MB"
            "Incoming Data Size","2,048 bytes"
            """
        let info = VPNStatusParser.parse(csv)
        #expect(info.serverName == "vpn.example.com")
        #expect(SoftEtherBackend.isConnected(info))
        #expect(info.uploadBytes == 1_572_864)
        #expect(info.downloadBytes == 2_048)
        #expect(info.encryption?.contains("AES128") == true)
    }

    @Test func sizeParsing() {
        #expect(VPNStatusParser.parseSize("12.5 KB") == 12_800)
        #expect(VPNStatusParser.parseSize("3 GB") == 3_221_225_472)
        #expect(VPNStatusParser.parseSize("42") == 42)
        #expect(VPNStatusParser.parseSize("-") == nil)
    }
}
