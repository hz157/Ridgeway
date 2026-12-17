import CryptoKit
import Foundation

public enum VPNConfigImportError: Error, LocalizedError, Equatable, Sendable {
    case invalidFile
    case unsupportedAuthType(UInt32)

    public var errorDescription: String? {
        switch self {
        case .invalidFile:
            return L10n.s(
                "这不是有效的 SoftEther VPN Client .vpn 配置文件。",
                "This is not a valid SoftEther VPN Client .vpn profile file.")
        case .unsupportedAuthType(let type):
            return L10n.s(
                "该 .vpn 文件使用不受支持的认证方式（类型 \(type)）。",
                "This .vpn file uses an unsupported authentication method (type \(type)).")
        }
    }
}

/// Parsed contents of a Windows SoftEther VPN Client `.vpn` export.
public struct ImportedVPNConfig: Equatable, Sendable {
    public var profileName: String
    public var host: String
    public var port: UInt16
    public var hub: String
    public var username: String
    public var authType: VPNAuthType
    public var nicName: String
    public var autoConnect: Bool
    /// Encoded hashed credential (see `StoredCredential`), if the file had one.
    public var credential: String?
    /// SHA-256 of the DER certificate stored in the file, if present.
    public var certificateSHA256: String?
    public var notes: String
    public var ignoredProxy: Bool
}

/// Imports the text configuration exported by the Windows SoftEther VPN Client
/// Manager ("Export VPN Connection Setting", `.vpn`). The format is the same
/// `declare root { ... }` text configuration used by SoftEther's Cfg.c
/// (`CiAccountToCfg` / `CiCfgToAccount`).
public enum VPNConfigImporter {
    private final class Node {
        var items: [String: Value] = [:]
        var folders: [String: Node] = [:]
    }

    private struct Value {
        let kind: String
        let value: String
    }

    public static func parse(data: Data, filename: String) throws -> ImportedVPNConfig {
        guard data.count <= 10 * 1024 * 1024,
            var text = String(data: data, encoding: .utf8)
        else {
            throw VPNConfigImportError.invalidFile
        }
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }

        let root = Node()
        var stack: [Node] = [root]
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line == "{" { continue }
            if line == "}" {
                if stack.count > 1 { stack.removeLast() }
                continue
            }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard let head = parts.first else { continue }
            if head.lowercased() == "declare", parts.count >= 2 {
                let name = unescape(parts[1]).lowercased()
                let node = Node()
                stack[stack.count - 1].folders[name] = node
                stack.append(node)
            } else if parts.count >= 3 {
                let kind = head.lowercased()
                let name = unescape(parts[1]).lowercased()
                let value = unescape(parts[2])
                stack[stack.count - 1].items[name] = Value(kind: kind, value: value)
            }
        }

        guard let accountRoot = root.folders["root"],
            let option = accountRoot.folders["clientoption"],
            let auth = accountRoot.folders["clientauth"]
        else {
            throw VPNConfigImportError.invalidFile
        }

        var host = string(option, "hostname")
        if let slash = host.firstIndex(of: "/") {
            host = String(host[..<slash])  // upstream appends a hint after "/" in Hostname
        }
        host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { throw VPNConfigImportError.invalidFile }

        let rawPort = UInt32(string(option, "port").trimmingCharacters(in: .whitespacesAndNewlines))
        let portNumber = rawPort ?? 443
        guard portNumber <= 65535 else { throw VPNConfigImportError.invalidFile }
        let port = portNumber == 0 ? UInt16(443) : UInt16(portNumber)

        var hub = string(option, "hubname").trimmingCharacters(in: .whitespacesAndNewlines)
        if hub.isEmpty { hub = "VPN" }

        let username = string(auth, "username").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawAuthType = UInt32(string(auth, "authtype").trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let authType: VPNAuthType
        var credential: String?
        switch rawAuthType {
        case 0:
            authType = .anonymous
        case 1, 2:
            guard !username.isEmpty else { throw VPNConfigImportError.invalidFile }
            authType = .password
            if rawAuthType == 1,
                let hashedBase64 = auth.items["hashedpassword"]?.value,
                let hashed = Data(base64Encoded: hashedBase64),
                hashed.count == 20
            {
                credential = StoredCredential.makeHashed(hex: hashed.map { String(format: "%02x", $0) }.joined())
            }
        default:
            throw VPNConfigImportError.unsupportedAuthType(rawAuthType)
        }

        var fingerprint: String?
        if let certBase64 = accountRoot.items["servercert"]?.value,
            let der = Data(base64Encoded: certBase64), !der.isEmpty
        {
            fingerprint = SHA256.hash(data: der).map { String(format: "%02x", $0) }.joined()
        }

        var nicName = string(option, "devicename").trimmingCharacters(in: .whitespacesAndNewlines)
        if nicName.isEmpty { nicName = "VPN" }

        var profileName = string(option, "accountname").trimmingCharacters(in: .whitespacesAndNewlines)
        if profileName.isEmpty {
            profileName = (filename as NSString).deletingPathExtension
        }
        if profileName.isEmpty { profileName = "Imported VPN" }

        let proxyType = UInt32(string(option, "proxytype").trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let proxyName = string(option, "proxyname").trimmingCharacters(in: .whitespacesAndNewlines)
        let ignoredProxy = proxyType != 0 || !proxyName.isEmpty

        let autoConnect = truthy(string(accountRoot, "startupaccount"))
        let notes = L10n.s("从 \(filename) 导入", "Imported from \(filename)")

        return ImportedVPNConfig(
            profileName: profileName,
            host: host,
            port: port,
            hub: hub,
            username: username,
            authType: authType,
            nicName: nicName,
            autoConnect: autoConnect,
            credential: credential,
            certificateSHA256: fingerprint,
            notes: notes,
            ignoredProxy: ignoredProxy
        )
    }

    private static func string(_ node: Node, _ key: String) -> String {
        node.items[key.lowercased()]?.value ?? ""
    }

    private static func truthy(_ value: String) -> Bool {
        let lower = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower == "true" || lower == "1" || lower == "yes"
    }

    /// Reverses SoftEther's CfgEscape(): `$` is the empty string and `$XX` is a
    /// raw byte; all other UTF-8 bytes are literal.
    private static func unescape(_ token: String) -> String {
        if token == "$" { return "" }
        let bytes = Array(token.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var index = 0
        while index < bytes.count {
            if bytes[index] == 0x24, index + 2 < bytes.count,
                let hi = hexValue(bytes[index + 1]), let lo = hexValue(bytes[index + 2])
            {
                out.append((hi << 4) | lo)
                index += 3
            } else {
                out.append(bytes[index])
                index += 1
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    private static func hexValue(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 0x30...0x39: return byte - 0x30
        case 0x41...0x46: return byte - 0x41 + 10
        case 0x61...0x66: return byte - 0x61 + 10
        default: return nil
        }
    }
}
