import Foundation
import Testing

@testable import SoftEtherCore

struct LocalizationTests {
    @Test func resolvesExplicitAndSystemLanguageIdentifiers() {
        #expect(L10n.resolvedLanguage(for: "zh-Hans") == .simplifiedChinese)
        #expect(L10n.resolvedLanguage(for: "zh-CN") == .simplifiedChinese)
        #expect(L10n.resolvedLanguage(for: "zh-Hant") == .traditionalChinese)
        #expect(L10n.resolvedLanguage(for: "zh-TW") == .traditionalChinese)
        #expect(L10n.resolvedLanguage(for: "zh-HK") == .traditionalChinese)
        #expect(L10n.resolvedLanguage(for: "ja-JP") == .japanese)
        #expect(L10n.resolvedLanguage(for: "en-US") == .english)
    }

    @Test func translatesAllFourLanguagesIncludingInterpolatedStrings() {
        #expect(L10n.translate("设置", "Settings", to: .simplifiedChinese) == "设置")
        #expect(L10n.translate("设置", "Settings", to: .english) == "Settings")
        #expect(L10n.translate("设置", "Settings", to: .traditionalChinese) == "設定")
        #expect(L10n.translate("服务器", "Server", to: .traditionalChinese) == "伺服器")
        #expect(L10n.translate("连接", "Connection", to: .traditionalChinese) == "連線")
        #expect(L10n.translate("设置", "Settings", to: .japanese) == "設定")
        #expect(L10n.translate("跟随系统", "Follow System", to: .japanese) == "システムに従う")
        // Dynamic strings use the same template matching as the running app.
        let english = "Connecting Office (vpn.example.com:443)"
        #expect(
            L10n.translate("正在连接 Office（vpn.example.com:443）", english, to: .japanese)
                == "Office（vpn.example.com:443）に接続しています")
    }

    @Test func oldSettingsDefaultToSystemLanguageAndAppearance() throws {
        let decoder = JSONDecoder()
        let old = try decoder.decode(AppSettings.self, from: Data(#"{"pollInterval":2.0}"#.utf8))
        #expect(old.languagePreference == "auto")
        #expect(old.appearancePreference == "system")

        let explicit = try decoder.decode(
            AppSettings.self,
            from: Data(#"{"languagePreference":"ja","appearancePreference":"dark"}"#.utf8)
        )
        #expect(explicit.languagePreference == "ja")
        #expect(explicit.appearancePreference == "dark")
    }
    @Test func brandIdentity() {
        #expect(Brand.codename == "Ridgeway")
        #expect(Brand.nameChinese == "越岭")
        #expect(Brand.softwareName == "Ridgeway")
        #expect(Brand.developerName == "hz157")
        #expect(Brand.repositoryURL == "https://github.com/hz157/Ridgeway")
        #expect(Brand.productName == "Ridgeway — SoftEther VPN Client for macOS")
        #expect(Brand.localizedName(for: .simplifiedChinese) == "越岭")
        #expect(Brand.localizedName(for: .traditionalChinese) == "越嶺")
        #expect(Brand.localizedName(for: .english) == "Ridgeway")
        #expect(Brand.tagline(for: .simplifiedChinese) == "越山海，连万物。")
        #expect(Brand.tagline(for: .traditionalChinese) == "越山海，連萬物。")
        #expect(Brand.tagline(for: .english) == "Beyond Boundaries.")
        #expect(Brand.tagline(for: .japanese) == "Beyond Boundaries.")
    }

}
