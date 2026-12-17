import Foundation

/// Product identity shared by the app and its tests.
public enum Brand {
    /// Project codename.
    public static let codename = "Ridgeway"
    /// Chinese product name (Simplified).
    public static let nameChinese = "越岭"
    /// Chinese product name (Traditional).
    public static let nameChineseTraditional = "越嶺"
    /// Software name shown in the interface.
    public static let softwareName = "Ridgeway"
    /// Developer handle shown in the About section.
    public static let developerName = "hz157"
    /// Public source repository.
    public static let repositoryURL = "https://github.com/hz157/Ridgeway"
    /// Full product name.
    public static let productName = "Ridgeway — SoftEther VPN Client for macOS"
    /// English brand tagline.
    public static let taglineEnglish = "Beyond Boundaries."
    /// Simplified Chinese brand tagline.
    public static let taglineChinese = "越山海，连万物。"
    /// Traditional Chinese brand tagline.
    public static let taglineTraditional = "越山海，連萬物。"

    public static func localizedName(for language: AppLanguage = L10n.current) -> String {
        switch language {
        case .simplifiedChinese: return nameChinese
        case .traditionalChinese: return nameChineseTraditional
        case .english, .japanese, .system: return codename
        }
    }

    public static func tagline(for language: AppLanguage = L10n.current) -> String {
        switch language {
        case .simplifiedChinese: return taglineChinese
        case .traditionalChinese: return taglineTraditional
        case .english, .japanese, .system: return taglineEnglish
        }
    }
}
