import Foundation

public enum SeconStatusParser {
    public static func parse(_ output: String) -> VPNConnectionInfo? {
        var values: [String: String] = [:]
        for line in output.split(separator: "\n") {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, !value.isEmpty else { continue }
            values[key] = value
        }
        guard !values.isEmpty else { return nil }

        let state = values["state"] ?? ""
        let normalizedState = state.lowercased()
        let isConnected = normalizedState.hasPrefix("connected")

        var info = VPNConnectionInfo(
            connectedAt: isConnected ? Date() : nil,
            sessionStatus: state,
            serverName: values["server"],
            encryption: isConnected ? "SoftEther · secon userspace engine" : nil,
            uploadBytes: bytes(from: values["sent"]),
            downloadBytes: bytes(from: values["received"]),
            raw: values
        )
        if let address = values["address"] {
            info.clientIP = address
        }
        if let gateway = values["gateway"] {
            info.defaultGateway = gateway
        }
        if let dns = values["dns"] {
            info.dnsServers = dns.split(separator: ",").map {
                $0.trimmingCharacters(in: .whitespaces)
            }
        }
        info.sessionName = values["session"]
        return info
    }

    public static func isConnected(_ info: VPNConnectionInfo) -> Bool {
        guard let state = info.sessionStatus?.lowercased() else { return false }
        return state.hasPrefix("connected")
    }

    private static func bytes(from text: String?) -> UInt64? {
        guard let text else { return nil }
        let digits = text.prefix { $0.isNumber }
        return UInt64(digits)
    }
}

/// Encodes a SoftEther hashed credential (SHA0(password || UPPER(user))) in the
/// keychain password slot. It is reusable for authentication but cannot be used
/// to recover the plaintext password.
public enum StoredCredential {
    public static let hashedPrefix = "$secon-hash$"

    public static func makeHashed(hex: String) -> String {
        hashedPrefix + hex.lowercased()
    }

    public static func hashedHex(from value: String?) -> String? {
        guard let value, value.hasPrefix(hashedPrefix) else { return nil }
        let hex = String(value.dropFirst(hashedPrefix.count)).lowercased()
        guard hex.count == 40, hex.allSatisfy({ $0.isHexDigit }) else { return nil }
        return hex
    }

    public static func isHashed(_ value: String?) -> Bool {
        hashedHex(from: value) != nil
    }
}

public enum SeconConfigBuilder {
    public static func profileName(for profile: VPNProfile) -> String {
        "sm-" + profile.id.uuidString.prefix(8).lowercased()
    }

    public static func config(profiles: [VPNProfile], passwords: [UUID: String], socket: String) -> String {
        var output = """
            [api]
            socket = "\(escape(socket))"
            group = "admin"

            """

        for profile in profiles {
            let name = profileName(for: profile)
            output += "[[profile]]\n"
            output += "name = \"\(escape(name))\"\n"
            output += "server = \"\(escape(profile.serverArgument))\"\n"
            output += "hub = \"\(escape(profile.hub))\"\n"
            output += "user = \"\(escape(profile.username))\"\n"
            if let credential = passwords[profile.id], !credential.isEmpty {
                if let hash = StoredCredential.hashedHex(from: credential) {
                    output += "hashed_password = \"\(escape(hash))\"\n"
                } else {
                    output += "password = \"\(escape(credential))\"\n"
                }
            }
            output += "mode = \"nic\"\n"
            output += "auto_connect = false\n"
            if let pin = profile.serverCertificateSHA256, !pin.isEmpty {
                let normalized = pin.lowercased().replacingOccurrences(of: ":", with: "")
                output += "cert_sha256 = \"\(escape(normalized))\"\n"
            }
            output += "\n[profile.nic]\n"
            output += "default_gateway = \(profile.routeAllTraffic ? "true" : "false")\n"
            output += "dns = \(profile.useVPNDNS ? "true" : "false")\n\n"
        }
        return output
    }

    private static func escape(_ value: String) -> String {
        var result = ""
        for scalar in value.unicodeScalars {
            switch scalar.value {
            case 0x22: result += "\\\""
            case 0x5C: result += "\\\\"
            case 0x08: result += "\\b"
            case 0x09: result += "\\t"
            case 0x0A: result += "\\n"
            case 0x0C: result += "\\f"
            case 0x0D: result += "\\r"
            case 0x00...0x1F: result += String(format: "\\u%04X", scalar.value)
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}

/// Builds the LaunchDaemon plist used to keep the privileged secon engine
/// running across app launches and reboots. Installing it asks for
/// administrator authorization once; later connections reuse the service.
public enum SeconServicePlist {
    public static let label = "com.softethermac.secon"
    public static let installedExecutablePath = "/Library/Application Support/SoftEtherMac/secon"
    public static let plistPath = "/Library/LaunchDaemons/\(label).plist"

    public static func build(executablePath: String, configPath: String, socketPath: String, logPath: String) -> String
    {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>\(xmlEscape(label))</string>
            <key>ProgramArguments</key>
            <array>
                <string>\(xmlEscape(executablePath))</string>
                <string>daemon</string>
                <string>--config</string>
                <string>\(xmlEscape(configPath))</string>
                <string>--socket</string>
                <string>\(xmlEscape(socketPath))</string>
            </array>
            <key>RunAtLoad</key>
            <true/>
            <key>KeepAlive</key>
            <true/>
            <key>StandardOutPath</key>
            <string>\(xmlEscape(logPath))</string>
            <key>StandardErrorPath</key>
            <string>\(xmlEscape(logPath))</string>
        </dict>
        </plist>
        """
    }

    public static func xmlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
