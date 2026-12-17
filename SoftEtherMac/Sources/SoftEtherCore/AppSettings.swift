import Foundation

public struct AppSettings: Codable, Equatable, Sendable {
    public var backendPath: String?
    public var serviceEndpoint: String
    public var autoConnectSavedProfiles: Bool
    public var pollInterval: Double
    public var showMenuBarExtra: Bool
    public var lastSelectedProfileID: UUID?
    /// "auto" (built-in engine when available), "secon" or "vpncmd".
    public var enginePreference: String
    /// When the main window is closed, hide the Dock icon and stay in the menu
    /// bar; reopening from the menu bar restores the Dock icon.
    public var hideDockWhenWindowClosed: Bool
    /// "auto" (follow the system) or an AppLanguage raw value.
    public var languagePreference: String
    /// "system", "light" or "dark".
    public var appearancePreference: String

    public init(
        backendPath: String? = nil,
        serviceEndpoint: String = "localhost",
        autoConnectSavedProfiles: Bool = false,
        pollInterval: Double = 2.0,
        showMenuBarExtra: Bool = true,
        lastSelectedProfileID: UUID? = nil,
        enginePreference: String = "auto",
        hideDockWhenWindowClosed: Bool = true,
        languagePreference: String = "auto",
        appearancePreference: String = "system"
    ) {
        self.backendPath = backendPath
        self.serviceEndpoint = serviceEndpoint
        self.autoConnectSavedProfiles = autoConnectSavedProfiles
        self.pollInterval = pollInterval
        self.showMenuBarExtra = showMenuBarExtra
        self.lastSelectedProfileID = lastSelectedProfileID
        self.enginePreference = enginePreference
        self.hideDockWhenWindowClosed = hideDockWhenWindowClosed
        self.languagePreference = languagePreference
        self.appearancePreference = appearancePreference
    }

    public static let `default` = AppSettings()

    private enum CodingKeys: String, CodingKey {
        case backendPath, serviceEndpoint, autoConnectSavedProfiles
        case pollInterval, showMenuBarExtra, lastSelectedProfileID, enginePreference
        case hideDockWhenWindowClosed, languagePreference, appearancePreference
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            backendPath: try c.decodeIfPresent(String.self, forKey: .backendPath),
            serviceEndpoint: try c.decodeIfPresent(String.self, forKey: .serviceEndpoint) ?? "localhost",
            autoConnectSavedProfiles: try c.decodeIfPresent(Bool.self, forKey: .autoConnectSavedProfiles) ?? false,
            pollInterval: try c.decodeIfPresent(Double.self, forKey: .pollInterval) ?? 2.0,
            showMenuBarExtra: try c.decodeIfPresent(Bool.self, forKey: .showMenuBarExtra) ?? true,
            lastSelectedProfileID: try c.decodeIfPresent(UUID.self, forKey: .lastSelectedProfileID),
            enginePreference: try c.decodeIfPresent(String.self, forKey: .enginePreference) ?? "auto",
            hideDockWhenWindowClosed: try c.decodeIfPresent(Bool.self, forKey: .hideDockWhenWindowClosed) ?? true,
            languagePreference: try c.decodeIfPresent(String.self, forKey: .languagePreference) ?? "auto",
            appearancePreference: try c.decodeIfPresent(String.self, forKey: .appearancePreference) ?? "system"
        )
    }
}
