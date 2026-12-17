import Foundation
import Testing

@testable import SoftEtherCore

struct CryptoTests {
    @Test func sha0KnownVectors() {
        #expect(SoftEtherCrypto.sha0(Data("abc".utf8)).hex == "0164b8a914cd2a5e74c4f7ff082c4d97f1edf880")
        #expect(SoftEtherCrypto.sha0(Data()).hex == "f96cea198ad1dd5617ac084a3d92c6107708c0ef")
        #expect(SoftEtherCrypto.sha0(Data("secretALICE".utf8)).hex == "0e782dacdb78918d73007999da81bc408906d451")
    }

    @Test func hashedPasswordMatchesSoftEtherConstruction() {
        #expect(
            SoftEtherCrypto.hashedPassword(username: "alice", password: "secret").hex
                == "0e782dacdb78918d73007999da81bc408906d451")
        let unicode = SoftEtherCrypto.hashedPassword(username: "用户", password: "p")
        #expect(unicode.count == 20)
    }

    @Test func securePassword() {
        let hashed = Data(repeating: 0x11, count: 20)
        let random = Data(repeating: 0x22, count: 20)
        let secure = SoftEtherCrypto.securePassword(hashedPassword: hashed, random: random)
        #expect(secure.count == 20)
        #expect(secure == SoftEtherCrypto.sha0(hashed + random))
    }

    @Test func ntlmPasswordHash() {
        #expect(
            SoftEtherCrypto.ntPasswordHash(password: "password").hex
                == "8846f7eaee8fb117ad06bdd830b7586c")
        #expect(
            SoftEtherCrypto.ntPasswordHash(password: "").hex
                == "31d6cfe0d16ae931b73c59d7e0c089c0")
    }
}

extension Data {
    fileprivate var hex: String { map { String(format: "%02x", $0) }.joined() }
}
