import CommonCrypto
import Foundation
import Security

/// Cryptographic primitives used by the SoftEther password-change protocol.
public enum SoftEtherCrypto {
    public static func sha0(_ data: Data) -> Data {
        var state: [UInt32] = [0x6745_2301, 0xEFCD_AB89, 0x98BA_DCFE, 0x1032_5476, 0xC3D2_E1F0]

        var message = [UInt8](data)
        let bitLength = UInt64(message.count) * 8
        message.append(0x80)
        while message.count % 64 != 56 {
            message.append(0)
        }
        for shift in stride(from: 56, through: 0, by: -8) {
            message.append(UInt8((bitLength >> UInt64(shift)) & 0xff))
        }

        var w = [UInt32](repeating: 0, count: 80)
        for blockStart in stride(from: 0, to: message.count, by: 64) {
            for t in 0..<16 {
                let i = blockStart + t * 4
                w[t] =
                    UInt32(message[i]) << 24
                    | UInt32(message[i + 1]) << 16
                    | UInt32(message[i + 2]) << 8
                    | UInt32(message[i + 3])
            }
            for t in 16..<80 {
                // SHA-0: intentionally no left rotation here.
                w[t] = w[t - 3] ^ w[t - 8] ^ w[t - 14] ^ w[t - 16]
            }

            var a = state[0]
            var b = state[1]
            var c = state[2]
            var d = state[3]
            var e = state[4]

            for t in 0..<80 {
                let f: UInt32
                let k: UInt32
                switch t {
                case 0..<20:
                    f = d ^ (b & (c ^ d))
                    k = 0x5A82_7999
                case 20..<40:
                    f = b ^ c ^ d
                    k = 0x6ED9_EBA1
                case 40..<60:
                    f = (b & c) | (d & (b | c))
                    k = 0x8F1B_BCDC
                default:
                    f = b ^ c ^ d
                    k = 0xCA62_C1D6
                }
                let temp = rotateLeft(a, 5) &+ e &+ f &+ k &+ w[t]
                e = d
                d = c
                c = rotateLeft(b, 30)
                b = a
                a = temp
            }

            state[0] = state[0] &+ a
            state[1] = state[1] &+ b
            state[2] = state[2] &+ c
            state[3] = state[3] &+ d
            state[4] = state[4] &+ e
        }

        var digest = Data(capacity: 20)
        for word in state {
            digest.appendUInt32BE(word)
        }
        return digest
    }

    /// SoftEther's `HashPassword`: SHA-0(password bytes + uppercase username).
    public static func hashedPassword(username: String, password: String) -> Data {
        var data = Data(password.utf8)
        for byte in username.utf8 {
            // Match SoftEther's byte-oriented StrUpper(): ASCII letters are folded,
            // all other UTF-8 bytes pass through untouched.
            data.append(byte >= 0x61 && byte <= 0x7A ? byte - 0x20 : byte)
        }
        return sha0(data)
    }

    /// SoftEther's `SecurePassword`: SHA-0(hashedPassword + serverRandom).
    public static func securePassword(hashedPassword: Data, random: Data) -> Data {
        var data = Data()
        data.append(hashedPassword)
        data.append(random)
        return sha0(data)
    }

    /// SoftEther's NT password hash: MD4 over a pseudo-Unicode expansion of the
    /// password bytes. The source writes each UTF-8 byte into the low byte of a
    /// UTF-16 code unit, so this is intentionally not String.utf16.
    public static func ntPasswordHash(password: String) -> Data {
        let bytes = Array(password.utf8)
        var unicode = [UInt8](repeating: 0, count: bytes.count * 2)
        for (index, byte) in bytes.enumerated() {
            unicode[index * 2] = byte
        }
        var digest = [UInt8](repeating: 0, count: Int(CC_MD4_DIGEST_LENGTH))
        if !unicode.isEmpty {
            unicode.withUnsafeBytes { buffer in
                _ = CC_MD4(buffer.baseAddress, CC_LONG(unicode.count), &digest)
            }
        } else {
            var empty: UInt8 = 0
            _ = CC_MD4(&empty, 0, &digest)
        }
        return Data(digest)
    }

    public static func sha256Hex(_ data: Data) -> String {
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBytes { buffer in
            _ = CC_SHA256(buffer.baseAddress, CC_LONG(data.count), &digest)
        }
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func randomBytes(_ count: Int) -> Data {
        var data = Data(count: count)
        if count > 0 {
            _ = data.withUnsafeMutableBytes { buffer in
                SecRandomCopyBytes(kSecRandomDefault, count, buffer.baseAddress!)
            }
        }
        return data
    }

    private static func rotateLeft(_ value: UInt32, _ bits: UInt32) -> UInt32 {
        (value << bits) | (value >> (32 - bits))
    }
}
