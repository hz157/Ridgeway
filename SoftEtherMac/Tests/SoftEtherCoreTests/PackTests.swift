import Foundation
import Testing

@testable import SoftEtherCore

struct PackTests {
    @Test func simpleIntEncoding() throws {
        var pack = Pack()
        pack.addInt("a", 1)
        let expected = Data([
            0x00, 0x00, 0x00, 0x01,
            0x00, 0x00, 0x00, 0x02,
            0x61,
            0x00, 0x00, 0x00, 0x00,
            0x00, 0x00, 0x00, 0x01,
            0x00, 0x00, 0x00, 0x01,
        ])
        #expect(pack.encoded == expected)
        #expect(try Pack.decode(expected) == pack)
    }

    @Test func roundTripAllTypes() throws {
        var pack = Pack()
        pack.addString("method", "password")
        pack.addString("hubname", "VPN")
        pack.addData("random", Data([0, 1, 2, 3]))
        pack.addUnicodeString("hello", "你好")
        pack.addInt("version", 502)

        let decoded = try Pack.decode(pack.encoded)
        #expect(decoded.string("method") == "password")
        #expect(decoded.string("hubname") == "VPN")
        #expect(decoded.data("random") == Data([0, 1, 2, 3]))
        #expect(decoded.string("hello") == "你好")
        #expect(decoded.int("version") == 502)
    }

    @Test func truncatedPackThrows() {
        #expect(throws: (any Error).self) {
            _ = try Pack.decode(Data([0, 0, 0, 1]))
        }
    }
}
