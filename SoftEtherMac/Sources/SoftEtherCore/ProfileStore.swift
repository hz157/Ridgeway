import Foundation

public struct ProfileStoreDocument: Codable, Sendable {
    public var formatVersion: Int
    public var profiles: [VPNProfile]

    public init(formatVersion: Int = 1, profiles: [VPNProfile] = []) {
        self.formatVersion = formatVersion
        self.profiles = profiles
    }
}

public final class ProfileStore {
    public let directory: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(directory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        self.directory = directory ?? Self.defaultDirectory(fileManager: fileManager)
        self.encoder = JSONCoding.makeEncoder(prettyPrinted: true)
        self.decoder = JSONCoding.makeDecoder()
    }

    public static func defaultDirectory(fileManager: FileManager = .default) -> URL {
        if let override = ProcessInfo.processInfo.environment["SOFTETHERMAC_DATA_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: (override as NSString).expandingTildeInPath, isDirectory: true)
        }
        let base =
            fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("SoftEtherMac", isDirectory: true)
    }

    public var profilesURL: URL {
        directory.appendingPathComponent("profiles.json")
    }

    public func load() throws -> [VPNProfile] {
        guard fileManager.fileExists(atPath: profilesURL.path) else { return [] }
        let data = try Data(contentsOf: profilesURL)
        let document = try decoder.decode(ProfileStoreDocument.self, from: data)
        return document.profiles
    }

    public func save(_ profiles: [VPNProfile]) throws {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let document = ProfileStoreDocument(profiles: profiles)
        let data = try encoder.encode(document)
        try data.write(to: profilesURL, options: [.atomic])
        try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: profilesURL.path)
    }

    public func loadSettings() -> AppSettings {
        let url = directory.appendingPathComponent("settings.json")
        guard let data = try? Data(contentsOf: url),
            let settings = try? decoder.decode(AppSettings.self, from: data)
        else {
            return .default
        }
        return settings
    }

    public func saveSettings(_ settings: AppSettings) {
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let url = directory.appendingPathComponent("settings.json")
        guard let data = try? encoder.encode(settings) else { return }
        try? data.write(to: url, options: [.atomic])
        try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
