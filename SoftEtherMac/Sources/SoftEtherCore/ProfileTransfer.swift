import CommonCrypto
import CryptoKit
import Foundation

public enum ProfileTransferError: Error, LocalizedError, Equatable, Sendable {
    case unsupportedFormat
    case unsupportedVersion(Int)
    case malformed
    case passphraseRequired
    case invalidPassphrase
    case weakPassphrase
    case cryptoFailure

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat:
            return L10n.s("这不是 SoftEtherMac 配置文件。", "This is not a SoftEtherMac profile file.")
        case .unsupportedVersion(let version):
            return L10n.s("配置文件版本 \(version) 不受支持。", "Profile file version \(version) is not supported.")
        case .malformed:
            return L10n.s("配置文件内容损坏或不完整。", "The profile file is damaged or incomplete.")
        case .passphraseRequired:
            return L10n.s("该配置文件已加密，请输入密码。", "This profile file is encrypted. Enter its passphrase.")
        case .invalidPassphrase:
            return L10n.s("密码错误，或文件已被篡改。", "Wrong passphrase, or the file has been tampered with.")
        case .weakPassphrase:
            return L10n.s("导出密码至少需要 8 个字符。", "The export passphrase must be at least 8 characters.")
        case .cryptoFailure:
            return L10n.s("加密或解密失败。", "Encryption or decryption failed.")
        }
    }
}

public struct ProfileBundle: Sendable {
    public var profiles: [VPNProfile]
    /// Passwords keyed by profile UUID. May be empty for a plain export.
    public var passwords: [UUID: String]
    public var exportedAt: Date

    public init(profiles: [VPNProfile], passwords: [UUID: String] = [:], exportedAt: Date = Date()) {
        self.profiles = profiles
        self.passwords = passwords
        self.exportedAt = exportedAt
    }
}

public enum ProfileTransfer {
    public static let formatIdentifier = "com.softether.mac.client.profiles"
    public static let currentVersion = 1
    public static let fileExtension = "seclient"

    // MARK: - Wire formats

    private struct Header: Codable {
        var format: String
        var version: Int
        var encrypted: Bool?
    }

    private struct ExportedProfile: Codable {
        var profile: VPNProfile
        var password: String?
    }

    private struct PlainDocument: Codable {
        var format: String
        var version: Int
        var exportedAt: Date
        var containsPasswords: Bool
        var profiles: [ExportedProfile]
    }

    private struct EncryptedDocument: Codable {
        var format: String
        var version: Int
        var encrypted: Bool
        var exportedAt: Date
        var kdf: String
        var iterations: Int
        var salt: String
        var cipher: String
        var payload: String
    }

    private static var encoder: JSONEncoder { JSONCoding.makeEncoder(prettyPrinted: true) }
    private static var decoder: JSONDecoder { JSONCoding.makeDecoder() }

    // MARK: - Export

    public static func exportData(
        profiles: [VPNProfile],
        passwords: [UUID: String],
        includePasswords: Bool,
        passphrase: String?
    ) throws -> Data {
        guard !profiles.isEmpty else { throw ProfileTransferError.malformed }

        let exportedProfiles = profiles.map { profile in
            ExportedProfile(
                profile: profile,
                password: includePasswords ? passwords[profile.id] : nil
            )
        }
        let plain = PlainDocument(
            format: formatIdentifier,
            version: currentVersion,
            exportedAt: Date(),
            containsPasswords: includePasswords,
            profiles: exportedProfiles
        )

        guard includePasswords else {
            return try encoder.encode(plain)
        }

        guard let passphrase, passphrase.count >= 8 else {
            throw ProfileTransferError.weakPassphrase
        }
        let plaintext = try encoder.encode(plain)
        let salt = SoftEtherCrypto.randomBytes(16)
        let key = try deriveKey(passphrase: passphrase, salt: salt, iterations: 210_000)
        let sealed: AES.GCM.SealedBox
        do {
            sealed = try AES.GCM.seal(plaintext, using: key)
        } catch {
            throw ProfileTransferError.cryptoFailure
        }
        guard let combined = sealed.combined else {
            throw ProfileTransferError.cryptoFailure
        }
        let encrypted = EncryptedDocument(
            format: formatIdentifier,
            version: currentVersion,
            encrypted: true,
            exportedAt: Date(),
            kdf: "PBKDF2-HMAC-SHA256",
            iterations: 210_000,
            salt: salt.base64EncodedString(),
            cipher: "AES-256-GCM",
            payload: combined.base64EncodedString()
        )
        return try encoder.encode(encrypted)
    }

    // MARK: - Import

    public static func inspect(data: Data) throws -> (encrypted: Bool, version: Int) {
        guard let header = try? decoder.decode(Header.self, from: data),
            header.format == formatIdentifier
        else {
            throw ProfileTransferError.unsupportedFormat
        }
        guard header.version <= currentVersion, header.version >= 1 else {
            throw ProfileTransferError.unsupportedVersion(header.version)
        }
        return (header.encrypted ?? false, header.version)
    }

    public static func importData(_ data: Data, passphrase: String?) throws -> ProfileBundle {
        let (encrypted, _) = try inspect(data: data)
        if encrypted {
            guard let passphrase, !passphrase.isEmpty else {
                throw ProfileTransferError.passphraseRequired
            }
            return try decrypt(data, passphrase: passphrase)
        }
        let document = try decoder.decode(PlainDocument.self, from: data)
        return makeBundle(from: document)
    }

    private static func decrypt(_ data: Data, passphrase: String) throws -> ProfileBundle {
        let document: EncryptedDocument
        do {
            document = try decoder.decode(EncryptedDocument.self, from: data)
        } catch {
            throw ProfileTransferError.malformed
        }
        guard document.format == formatIdentifier,
            document.cipher == "AES-256-GCM",
            let salt = Data(base64Encoded: document.salt),
            let combined = Data(base64Encoded: document.payload)
        else {
            throw ProfileTransferError.malformed
        }
        let key: SymmetricKey
        do {
            key = try deriveKey(passphrase: passphrase, salt: salt, iterations: document.iterations)
        } catch {
            throw ProfileTransferError.cryptoFailure
        }
        let plaintext: Data
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            plaintext = try AES.GCM.open(box, using: key)
        } catch {
            throw ProfileTransferError.invalidPassphrase
        }
        let plain: PlainDocument
        do {
            plain = try decoder.decode(PlainDocument.self, from: plaintext)
        } catch {
            throw ProfileTransferError.malformed
        }
        return makeBundle(from: plain)
    }

    private static func makeBundle(from document: PlainDocument) -> ProfileBundle {
        var passwords: [UUID: String] = [:]
        for exported in document.profiles {
            if let password = exported.password, !password.isEmpty {
                passwords[exported.profile.id] = password
            }
        }
        return ProfileBundle(
            profiles: document.profiles.map(\.profile),
            passwords: passwords,
            exportedAt: document.exportedAt
        )
    }

    // MARK: - KDF

    private static func deriveKey(passphrase: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        guard iterations >= 10_000, iterations <= 2_000_000 else {
            throw ProfileTransferError.cryptoFailure
        }
        var key = [UInt8](repeating: 0, count: 32)
        let passwordBytes = Array(passphrase.utf8)
        let status = passwordBytes.withUnsafeBufferPointer { passwordBuffer in
            salt.withUnsafeBytes { saltBuffer in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    passwordBuffer.baseAddress?.withMemoryRebound(to: Int8.self, capacity: passwordBytes.count) { $0 },
                    passwordBytes.count,
                    saltBuffer.bindMemory(to: UInt8.self).baseAddress,
                    salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    UInt32(iterations),
                    &key,
                    key.count
                )
            }
        }
        guard status == kCCSuccess else { throw ProfileTransferError.cryptoFailure }
        return SymmetricKey(data: Data(key))
    }
}
