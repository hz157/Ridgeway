import Foundation

public enum VPNAuthType: String, Codable, CaseIterable, Identifiable, Sendable {
    case password
    case anonymous

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .password:
            return L10n.s("用户名 / 密码", "Username / Password")
        case .anonymous:
            return L10n.s("匿名登录", "Anonymous")
        }
    }
}

/// A saved VPN connection definition.
///
/// Passwords are deliberately **not** part of this type: secrets live in the macOS
/// Keychain and are only attached to an export when the user explicitly asks for it.
public struct VPNProfile: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var host: String
    public var port: UInt16
    public var hub: String
    public var username: String
    public var authType: VPNAuthType
    public var nicName: String
    public var autoConnect: Bool
    public var rememberPassword: Bool
    /// Send all traffic through the VPN (0.0.0.0/0). Off by default so that the
    /// local network and other VPN clients keep working; routes pushed by the
    /// server via DHCP are still honoured in split-tunnel mode.
    public var routeAllTraffic: Bool
    /// Use the DNS servers pushed by the VPN server. Off by default to avoid
    /// changing name resolution for the whole system.
    public var useVPNDNS: Bool
    /// SHA-256 of the DER-encoded server certificate, lowercase hex.
    public var serverCertificateSHA256: String?
    public var notes: String
    public var createdAt: Date
    public var lastConnectedAt: Date?
    /// The account name used inside the SoftEther VPN Client service.
    public var accountName: String

    public init(
        id: UUID = UUID(),
        name: String = "",
        host: String = "",
        port: UInt16 = 443,
        hub: String = "VPN",
        username: String = "",
        authType: VPNAuthType = .password,
        nicName: String = "VPN",
        autoConnect: Bool = false,
        rememberPassword: Bool = true,
        routeAllTraffic: Bool = false,
        useVPNDNS: Bool = false,
        serverCertificateSHA256: String? = nil,
        notes: String = "",
        createdAt: Date = Date(),
        lastConnectedAt: Date? = nil,
        accountName: String? = nil
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.hub = hub
        self.username = username
        self.authType = authType
        self.nicName = nicName
        self.autoConnect = autoConnect
        self.rememberPassword = rememberPassword
        self.routeAllTraffic = routeAllTraffic
        self.useVPNDNS = useVPNDNS
        self.serverCertificateSHA256 = serverCertificateSHA256
        self.notes = notes
        self.createdAt = createdAt
        self.lastConnectedAt = lastConnectedAt
        self.accountName = accountName ?? Self.makeAccountName(for: id)
    }

    public static func makeAccountName(for id: UUID) -> String {
        // Kept short: SoftEther account names are limited to 255 UTF-8 bytes, and this
        // prefix also makes the entries easy to recognise in the native client.
        "MacClient-" + id.uuidString.prefix(8).lowercased()
    }

    /// `host:port`, with IPv6 literals bracketed for vpncmd's host parser.
    public var serverArgument: String {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains(":") && !trimmed.hasPrefix("[") {
            return "[\(trimmed)]:\(port)"
        }
        return "\(trimmed):\(port)"
    }

    public var displayAddress: String {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains(":") && !trimmed.hasPrefix("[") {
            return "[\(trimmed)]:\(port)"
        }
        return "\(trimmed):\(port)"
    }

    public var initials: String {
        let source = name.isEmpty ? host : name
        let parts = source.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "_" })
        let letters = parts.prefix(2).compactMap { $0.first }.map(String.init).joined()
        return letters.isEmpty ? "SE" : letters.uppercased()
    }

    public var validationErrors: [ProfileValidationError] {
        var errors: [ProfileValidationError] = []

        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append(.emptyName)
        }
        if host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append(.emptyHost)
        }
        if port == 0 {
            errors.append(.invalidPort)
        }
        if hub.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append(.emptyHub)
        }
        if authType == .password && username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append(.emptyUsername)
        }
        if nicName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors.append(.emptyNIC)
        }

        let unsafeValues: [(String, String)] = [
            ("name", name),
            ("host", host),
            ("hub", hub),
            ("username", username),
            ("nicName", nicName),
        ]
        for (label, value) in unsafeValues where value.contains("\n") || value.contains("\r") || value.contains("\0") {
            errors.append(.unsafeValue(label))
        }

        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedHost.contains(" ") || trimmedHost.contains("\t") || trimmedHost.contains("://") {
            errors.append(.invalidHost)
        }

        return errors
    }
}

public enum ProfileValidationError: Error, Equatable, LocalizedError, Sendable {
    case emptyName
    case emptyHost
    case invalidHost
    case invalidPort
    case emptyHub
    case emptyUsername
    case emptyNIC
    case unsafeValue(String)

    public var errorDescription: String? {
        switch self {
        case .emptyName:
            return L10n.s("请填写连接名称。", "Enter a connection name.")
        case .emptyHost:
            return L10n.s("请填写服务器地址。", "Enter a server address.")
        case .invalidHost:
            return L10n.s("服务器地址不能包含空格。", "The server address cannot contain spaces.")
        case .invalidPort:
            return L10n.s("端口必须在 1-65535 之间。", "The port must be between 1 and 65535.")
        case .emptyHub:
            return L10n.s("请填写虚拟 Hub 名称。", "Enter a virtual hub name.")
        case .emptyUsername:
            return L10n.s("请填写用户名。", "Enter a user name.")
        case .emptyNIC:
            return L10n.s("请填写虚拟网卡名称。", "Enter a virtual network adapter name.")
        case .unsafeValue(let field):
            return L10n.s(
                "“\(field)”包含不允许的换行或控制字符。",
                "“\(field)” contains a newline or control character.")
        }
    }
}

// MARK: - Backwards-compatible decoding

extension VPNProfile {
    private enum CodingKeys: String, CodingKey {
        case id, name, host, port, hub, username, authType, nicName
        case autoConnect, rememberPassword, routeAllTraffic, useVPNDNS
        case serverCertificateSHA256
        case notes, createdAt, lastConnectedAt, accountName
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.init(
            id: id,
            name: try c.decodeIfPresent(String.self, forKey: .name) ?? "",
            host: try c.decodeIfPresent(String.self, forKey: .host) ?? "",
            port: try c.decodeIfPresent(UInt16.self, forKey: .port) ?? 443,
            hub: try c.decodeIfPresent(String.self, forKey: .hub) ?? "VPN",
            username: try c.decodeIfPresent(String.self, forKey: .username) ?? "",
            authType: try c.decodeIfPresent(VPNAuthType.self, forKey: .authType) ?? .password,
            nicName: try c.decodeIfPresent(String.self, forKey: .nicName) ?? "VPN",
            autoConnect: try c.decodeIfPresent(Bool.self, forKey: .autoConnect) ?? false,
            rememberPassword: try c.decodeIfPresent(Bool.self, forKey: .rememberPassword) ?? true,
            routeAllTraffic: try c.decodeIfPresent(Bool.self, forKey: .routeAllTraffic) ?? false,
            useVPNDNS: try c.decodeIfPresent(Bool.self, forKey: .useVPNDNS) ?? false,
            serverCertificateSHA256: try c.decodeIfPresent(String.self, forKey: .serverCertificateSHA256),
            notes: try c.decodeIfPresent(String.self, forKey: .notes) ?? "",
            createdAt: try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date(),
            lastConnectedAt: try c.decodeIfPresent(Date.self, forKey: .lastConnectedAt),
            accountName: try c.decodeIfPresent(String.self, forKey: .accountName) ?? Self.makeAccountName(for: id)
        )
    }
}
