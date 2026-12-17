import Foundation

/// Builds `vpncmd /IN` scripts. Keeping this pure makes the command sequence easy to
/// audit and unit-test without a running SoftEther service.
public enum VPNCmdCommandBuilder {
    public static func quoted(_ value: String) -> String {
        // SoftEther's UniParseCmdLine tokenizer treats "" as one literal quote.
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }

    public static func validateForScript(_ value: String, field: String) throws {
        if value.contains("\n") || value.contains("\r") || value.contains("\0") {
            throw VPNCmdBuilderError.unsupportedCharacter(field)
        }
    }

    public static func accountCreate(_ profile: VPNProfile) throws -> String {
        try validateForScript(profile.accountName, field: "accountName")
        try validateForScript(profile.host, field: "host")
        try validateForScript(profile.hub, field: "hub")
        try validateForScript(profile.username, field: "username")
        try validateForScript(profile.nicName, field: "nicName")
        return "AccountCreate \(quoted(profile.accountName)) "
            + "/SERVER:\(quoted(profile.serverArgument)) "
            + "/HUB:\(quoted(profile.hub)) "
            + "/USERNAME:\(quoted(profile.username)) "
            + "/NICNAME:\(quoted(profile.nicName))"
    }

    public static func configureCommands(profile: VPNProfile, password: String?) throws -> [String] {
        guard let password, profile.authType == .password else {
            return [
                "AccountSet \(quoted(profile.accountName)) /SERVER:\(quoted(profile.serverArgument)) /HUB:\(quoted(profile.hub))",
                "AccountUsernameSet \(quoted(profile.accountName)) /USERNAME:\(quoted(profile.username))",
                "AccountNicSet \(quoted(profile.accountName)) /NICNAME:\(quoted(profile.nicName))",
                "AccountAnonymousSet \(quoted(profile.accountName))",
            ]
        }
        try validateForScript(password, field: "password")
        return [
            "AccountSet \(quoted(profile.accountName)) /SERVER:\(quoted(profile.serverArgument)) /HUB:\(quoted(profile.hub))",
            "AccountUsernameSet \(quoted(profile.accountName)) /USERNAME:\(quoted(profile.username))",
            "AccountNicSet \(quoted(profile.accountName)) /NICNAME:\(quoted(profile.nicName))",
            "AccountPasswordSet \(quoted(profile.accountName)) /PASSWORD:\(quoted(password)) /TYPE:standard",
        ]
    }

    public static func connect(_ profile: VPNProfile) -> String {
        "AccountConnect \(quoted(profile.accountName))"
    }

    public static func disconnect(_ profile: VPNProfile) -> String {
        "AccountDisconnect \(quoted(profile.accountName))"
    }

    public static func delete(_ profile: VPNProfile) -> String {
        "AccountDelete \(quoted(profile.accountName))"
    }

    public static func statusGet(_ profile: VPNProfile) -> String {
        "AccountStatusGet \(quoted(profile.accountName))"
    }

    public static func accountGet(_ profile: VPNProfile) -> String {
        "AccountGet \(quoted(profile.accountName))"
    }

    public static func nicCreate(_ name: String) throws -> String {
        try validateForScript(name, field: "nicName")
        return "NicCreate \(quoted(name))"
    }
}

public enum VPNCmdBuilderError: Error, LocalizedError, Equatable, Sendable {
    case unsupportedCharacter(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedCharacter(let field):
            return L10n.s(
                "\(field) 包含换行或控制字符，无法写入 vpncmd 脚本。",
                "\(field) contains a newline or control character and cannot be passed to vpncmd.")
        }
    }
}
