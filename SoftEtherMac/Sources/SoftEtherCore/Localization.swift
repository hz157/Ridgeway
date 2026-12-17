import Foundation

/// UI language preference and localization catalog (Simplified/Traditional Chinese, English, Japanese).
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system = "auto"
    case simplifiedChinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"
    case english = "en"
    case japanese = "ja"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: return L10n.s("跟随系统", "Follow System")
        case .simplifiedChinese: return "简体中文"
        case .traditionalChinese: return "繁體中文"
        case .english: return "English"
        case .japanese: return "日本語"
        }
    }
}

public enum L10n {
    public static var preference: String = "auto"

    public static func resolvedLanguage(for preference: String? = nil) -> AppLanguage {
        let raw = (preference ?? self.preference).lowercased()
        if raw != "auto" && raw != "system" {
            if raw.hasPrefix("zh-hant") || raw.hasPrefix("zh-tw") || raw.hasPrefix("zh-hk") || raw.hasPrefix("zh-mo") {
                return .traditionalChinese
            }
            if raw.hasPrefix("zh") { return .simplifiedChinese }
            if raw.hasPrefix("ja") { return .japanese }
            if raw.hasPrefix("en") { return .english }
        }
        for identifier in Locale.preferredLanguages {
            let lower = identifier.lowercased()
            if lower.hasPrefix("zh-hant") || lower.hasPrefix("zh-tw") || lower.hasPrefix("zh-hk")
                || lower.hasPrefix("zh-mo")
            {
                return .traditionalChinese
            }
            if lower.hasPrefix("zh") { return .simplifiedChinese }
            if lower.hasPrefix("ja") { return .japanese }
            if lower.hasPrefix("en") { return .english }
        }
        return .english
    }

    public static var current: AppLanguage { resolvedLanguage() }

    public static var isChinese: Bool {
        current == .simplifiedChinese || current == .traditionalChinese
    }

    public static func setPreference(_ raw: String) {
        preference = raw
    }

    public static func s(_ chinese: String, _ english: String) -> String {
        translate(chinese, english, to: current)
    }

    public static func translate(_ chinese: String, _ english: String, to language: AppLanguage) -> String {
        switch language {
        case .system: return translate(chinese, english, to: resolvedLanguage())
        case .simplifiedChinese: return chinese
        case .english: return english
        case .traditionalChinese: return toTraditional(chinese)
        case .japanese:
            if let exact = japanese[english] { return exact }
            for entry in japanesePatterns {
                let ns = english as NSString
                let range = NSRange(location: 0, length: ns.length)
                guard let match = entry.regex.firstMatch(in: english, options: [], range: range),
                    match.numberOfRanges == entry.groups + 1
                else { continue }
                var result = entry.template
                for index in stride(from: entry.groups, through: 1, by: -1) {
                    let value = ns.substring(with: match.range(at: index))
                    result = result.replacingOccurrences(of: "{\(index - 1)}", with: value)
                }
                return result
            }
            return english
        }
    }

    private static let japanese: [String: String] = [
        "(no log yet)": "（ログはまだありません）",
        "Access services in Japan": "日本向けサービスへのアクセス",
        "Adapter": "アダプター",
        "Also update the keychain and VPN Client password": "キーチェーンと VPN Client のパスワードも更新する",
        "Anonymous": "匿名",
        "Appearance": "外観",
        "At least 8 characters": "8 文字以上",
        "Authentication": "認証方式",
        "Auto": "自動",
        "Auto Connect": "自動接続",
        "Auto-connect only handles profiles with saved passwords; missing passwords are skipped and logged.":
            "自動接続はパスワードが保存された接続のみ対象です。パスワードがない接続はスキップしてログに記録します。",
        "Auto-detect": "自動検出",
        "BUILT-IN ENGINE": "内蔵エンジン",
        "Backend is ready": "バックエンドの準備ができました",
        "Backend ready": "バックエンド準備完了",
        "Backend service ready": "バックエンドサービス利用可能",
        "Backend settings": "バックエンド設定",
        "Backend unavailable": "バックエンド利用不可",
        "Based on SoftEther VPN; bundled arm64 secon engine and official vpncmd/vpnclient 5.02.":
            "SoftEther VPN をベースに、arm64 secon エンジンと公式 vpncmd/vpnclient 5.02 を同梱しています。",
        "Beyond Boundaries.": "Beyond Boundaries.",
        "Browse…": "参照…",
        "Built-in arm64 (recommended)": "内蔵 arm64（推奨）",
        "Built-in arm64 engine ready": "内蔵 arm64 エンジン準備完了",
        "Bundled with Ridgeway; no separate download": "Ridgeway に同梱（別途ダウンロード不要）",
        "Bundled with SoftEtherMac; no separate download": "SoftEtherMac に同梱（別途ダウンロード不要）",
        "CONNECTIONS": "接続",
        "CREDENTIALS": "認証情報",
        "Cancel": "キャンセル",
        "Certificate matches the pinned fingerprint": "サーバー証明書は固定されたフィンガープリントと一致します",
        "Certificate pin cleared": "証明書の固定を解除しました",
        "Certificate pin saved": "証明書を固定しました",
        "Certificate verification failed": "証明書の検証に失敗しました",
        "Change Password": "パスワードを変更",
        "Change Server Password": "サーバーパスワードを変更",
        "Change Server Password…": "サーバーパスワードを変更…",
        "Changes apply on the next connection": "変更は次回の接続時に反映されます",
        "Check": "確認",
        "Check Again": "再確認",
        "Check Backend": "バックエンドを確認",
        "Choose a connection from the sidebar to see its status and settings.": "サイドバーから接続を選択すると、状態と設定が表示されます。",
        "Choose vpncmd": "vpncmd を選択",
        "Choose vpncmd in the app, or let it auto-detect": "アプリで vpncmd を選択するか、自動検出を使用してください",
        "Choose vpncmd…": "vpncmd を選択…",
        "Clear": "クリア",
        "Close": "閉じる",
        "Compare the SHA-256 fingerprint below with your server administrator before the password is sent:":
            "パスワードが送信される前に、以下の SHA-256 フィンガープリントをサーバー管理者の値と比較してください:",
        "Configure SoftEther VPN credentials": "SoftEther VPN のログイン情報を設定",
        "Configure a server, virtual hub and credentials, then connect with one click.":
            "サーバー、仮想ハブ、認証情報を設定し、ワンクリックで接続します。",
        "Confirm New Password": "新しいパスワードの確認",
        "Confirm Passphrase": "パスフレーズの確認",
        "Connect": "接続",
        "Connect Now": "今すぐ接続",
        "Connect VPN": "VPN に接続",
        "Connect automatically at launch": "起動時に自動接続する",
        "Connect profiles marked auto-connect at launch": "起動時に自動接続にチェックされた接続を接続する",
        "Connect your first SoftEther VPN": "最初の SoftEther VPN に接続",
        "Connected": "接続済み",
        "Connecting": "接続中",
        "Connecting to the server timed out.": "サーバーへの接続がタイムアウトしました。",
        "Connection": "接続",
        "Connection Engine": "接続エンジン",
        "Connection Name": "接続名",
        "Connection failed": "接続に失敗しました",
        "Connection parameters": "接続パラメーター",
        "Connection, data and about": "接続、データ、アプリ情報",
        "Connections and account management use the official SoftEther vpncmd/vpnclient. Password changes use the built-in SoftEther protocol implementation and do not require the backend.":
            "接続とアカウント管理には公式 SoftEther vpncmd/vpnclient を使用します。パスワード変更は内蔵の SoftEther プロトコル実装を使用し、バックエンドは不要です。",
        "Connections require the SoftEther VPN Client": "接続には SoftEther VPN Client が必要です",
        "Connections use the bundled Apple Silicon userspace engine (utun), so no TAP driver is required. The official vpncmd/vpnclient 5.02 is bundled as a legacy backend and can be used on older macOS versions. Password changes need no backend.":
            "接続には同梱の Apple Silicon ユーザー空間エンジン（utun）を使用するため、TAP ドライバーは不要です。公式 vpncmd/vpnclient 5.02 もレガシーバックエンドとして同梱され、旧版 macOS で使用できます。パスワード変更にはバックエンドは不要です。",
        "Copied": "コピーしました",
        "Copy": "コピー",
        "Copy created": "コピーを作成しました",
        "Could not connect to the server.": "サーバーに接続できませんでした。",
        "Could not open file": "ファイルを開けませんでした",
        "Could not parse the HTTP status line.": "HTTP ステータス行を解析できませんでした。",
        "Could not start service": "サービスを開始できません",
        "Could not verify server certificate": "サーバー証明書を検証できません",
        "Create a portable .seclient file": "ポータブルな .seclient ファイルを作成",
        "Credentials & server identity": "認証情報とサーバー ID",
        "Cumulative upload / download accounting": "累計アップロード / ダウンロード",
        "Current connection only": "現在の接続のみ",
        "Current password": "現在のパスワード",
        "DATA": "データ",
        "Dark": "ダーク",
        "Delete": "削除",
        "Delete Connection": "接続を削除",
        "Deleted": "削除しました",
        "Demo mode: sample profiles loaded": "デモモード：サンプル接続を読み込みました",
        "Disconnect": "切断",
        "Disconnect VPN": "VPN を切断",
        "Disconnect failed": "切断に失敗しました",
        "Disconnected": "未接続",
        "Disconnecting": "切断中",
        "Disconnecting…": "切断しています…",
        "Done": "完了",
        "Down": "ダウンロード",
        "Download SoftEther": "SoftEther をダウンロード",
        "Download and install the SoftEther VPN Client": "SoftEther VPN Client をダウンロードしてインストール",
        "Duplicate": "複製",
        "Edit": "編集",
        "Edit Connection": "接続を編集",
        "Edit Connection…": "接続を編集…",
        "Encrypted Profile File": "暗号化されたプロファイルファイル",
        "Encrypted with a passphrase (AES-256-GCM + PBKDF2)": "パスフレーズで暗号化（AES-256-GCM + PBKDF2）",
        "Encryption or decryption failed.": "暗号化または復号に失敗しました。",
        "Engineering and internal services": "開発と社内サービス",
        "Enter a connection name.": "接続名を入力してください。",
        "Enter a new password": "新しいパスワードを入力してください",
        "Enter a server address and port.": "サーバーアドレスとポートを入力してください。",
        "Enter a server address.": "サーバーアドレスを入力してください。",
        "Enter a user name.": "ユーザー名を入力してください。",
        "Enter a virtual hub name.": "仮想ハブ名を入力してください。",
        "Enter a virtual hub.": "仮想ハブを入力してください。",
        "Enter a virtual network adapter name.": "仮想ネットワークアダプター名を入力してください。",
        "Enter password (optional)": "パスワードを入力（省略可能）",
        "Enter the old password.": "旧パスワードを入力してください。",
        "Establishing secure tunnel…": "安全なトンネルを確立しています…",
        "Export": "エクスポート",
        "Export Profiles": "接続設定をエクスポート",
        "Export Profiles…": "接続設定をエクスポート…",
        "Export profiles": "接続設定をエクスポート",
        "Export…": "エクスポート…",
        "Failed": "失敗",
        "First connection: verify the server certificate": "初回接続：サーバー証明書を確認",
        "Follow System": "システムに従う",
        "Full tunnel: route all traffic through the VPN": "フルトンネル：すべての通信を VPN 経由にする",
        "GENERAL": "一般",
        "Home Lab": "家庭ラボ",
        "Import": "インポート",
        "Import Profiles": "接続設定をインポート",
        "Import Profiles…": "接続設定をインポート…",
        "Import failed": "インポートに失敗しました",
        "Import profiles": "接続設定をインポート",
        "Important": "重要",
        "Imported .vpn profile": ".vpn プロファイルをインポートしました",
        "Imported profile files must be 10 MB or smaller.": "インポートするプロファイルファイルは 10 MB 以下にしてください。",
        "Import…": "インポート…",
        "Include passwords": "パスワードを含める",
        "Incomplete connection settings": "接続設定が不完全です",
        "Invalid data in the keychain.": "キーチェーン内のデータが無効です。",
        "LOGIN": "ログイン",
        "Language": "言語",
        "Leave empty to auto-detect common locations": "空欄にすると一般的な場所を自動検出します",
        "Light": "ライト",
        "Logs": "ログ",
        "More": "その他",
        "NAS and test environment": "NAS とテスト環境",
        "NOTES": "メモ",
        "New Connection": "新規接続",
        "New Password": "新しいパスワード",
        "New connection": "新規接続",
        "New connection (⌘N)": "新規接続 (⌘N)",
        "No connections": "接続はありません",
        "No log entries": "ログはありません",
        "No matches": "一致するものなし",
        "No passwords or secrets are logged": "パスワードや秘密情報は記録されません",
        "No pinned fingerprint yet. You will be asked to verify it.": "フィンガープリントはまだ固定されていません。接続時に確認を求められます。",
        "Not saved; asked when connecting": "保存されていません（接続時に確認）",
        "Notes": "メモ",
        "OK": "OK",
        "OPTIONS": "オプション",
        "Off": "オフ",
        "Off by default: only routes pushed by the server via DHCP are added, so the local network and other VPN clients keep working.":
            "既定ではオフ：サーバーが DHCP で通知した経路のみを追加するため、ローカルネットワークや他の VPN クライアントに影響しません。",
        "Off by default: system DNS is left untouched. When enabled, domains from DHCP are resolved with the VPN DNS servers.":
            "既定ではオフ：システム DNS は変更しません。有効にすると DHCP で通知されたドメインを VPN DNS で解決します。",
        "Office Network": "社内ネットワーク",
        "Official vpncmd (older macOS)": "公式 vpncmd（旧版 macOS）",
        "Old Password": "旧パスワード",
        "On": "オン",
        "Open Download Page": "ダウンロードページを開く",
        "Open Ridgeway": "Ridgeway を開く",
        "Open SoftEtherMac": "SoftEtherMac を開く",
        "Operation Log": "操作ログ",
        "Operation log": "操作ログ",
        "Passphrase": "パスフレーズ",
        "Password": "パスワード",
        "Password Changed": "パスワードを変更しました",
        "Password Required": "パスワードが必要です",
        "Password changed": "パスワードを変更しました",
        "Password changes use the SoftEther protocol directly.": "パスワード変更は SoftEther プロトコルを直接使用します。",
        "Passwords stay in the local keychain and are never written to the profile file. Export can optionally include them.":
            "パスワードはローカルキーチェーンのみに保存され、設定ファイルには書き込まれません。エクスポート時に含めるか選択できます。",
        "Port": "ポート",
        "Preparing": "準備中",
        "Preparing connection…": "接続を準備しています…",
        "Profile file too large": "プロファイルファイルが大きすぎます",
        "Profiles exported": "接続設定をエクスポートしました",
        "Profiles in Application Support, passwords in the keychain": "設定は Application Support、パスワードはキーチェーンに保存されます",
        "Protocol error.": "プロトコルエラー。",
        "Proxy settings from the .vpn file were not imported.": ".vpn ファイルのプロキシ設定はインポートされませんでした。",
        "Quit": "終了",
        "Ready to connect": "接続の準備ができています",
        "Recent sessions": "最近の記録",
        "Repeat": "再入力",
        "Repeat the new password": "新しいパスワードを再入力",
        "Reset": "リセット",
        "Retry": "再試行",
        "Ridgeway does not bundle SoftEther binaries. To connect, run the SoftEther VPN Client service on this Mac and let the app find vpncmd.":
            "Ridgeway は SoftEther バイナリを同梱していません。接続するには、この Mac で SoftEther VPN Client サービスを実行し、アプリが vpncmd を見つけられるようにしてください。",
        "SECURITY": "セキュリティ",
        "SERVER": "サーバー",
        "SERVICE ENDPOINT": "サービスエンドポイント",
        "SHA-256 fingerprint": "SHA-256 フィンガープリント",
        "SSL encrypted": "SSL 暗号化",
        "Save": "保存",
        "Save in keychain": "キーチェーンに保存",
        "Save password in the keychain": "パスワードをキーチェーンに保存",
        "Saved": "保存しました",
        "Saved in the macOS keychain": "macOS キーチェーンに保存済み",
        "Saved; leave blank to keep": "保存済み。変更しない場合は空欄のままにしてください",
        "Scope": "対象",
        "Search": "検索",
        "Select a connection": "接続を選択してください",
        "Select a connection first.": "先に接続を選択してください。",
        "Server": "サーバー",
        "Server Address": "サーバーアドレス",
        "Server Certificate": "サーバー証明書",
        "Server password changed successfully": "サーバーパスワードを変更しました",
        "Service not ready": "サービス準備未完了",
        "Sessions": "接続回数",
        "Set Up": "セットアップ",
        "Set Up the VPN Backend": "VPN バックエンドのセットアップ",
        "Settings": "設定",
        "Settings…": "設定…",
        "Show Logs": "ログを表示",
        "Show in Finder": "Finder で表示",
        "SoftEther VPN Client ready": "SoftEther VPN Client 準備完了",
        "SoftEther client service ready": "SoftEther クライアントサービス準備完了",
        "SoftEtherMac does not bundle SoftEther binaries. To connect, run the SoftEther VPN Client service on this Mac and let the app find vpncmd.":
            "SoftEtherMac には SoftEther のバイナリは含まれていません。この Mac に SoftEther VPN Client サービスをインストールして実行し、vpncmd を検出できるようにしてください。",
        "SoftEtherMac needs one-time administrator authorization to install its background connection service (later connections will not ask again)":
            "SoftEtherMac はバックグラウンド接続サービスのインストールに一度だけ管理者認証が必要です（以降の接続では再入力不要です）",
        "Start Service": "接続サービスを開始",
        "Start the service first, or run sudo vpnclient start in Terminal.":
            "先にサービスを開始するか、ターミナルで sudo vpnclient start を実行してください。",
        "Start the service: sudo vpnclient start": "サービスを開始：sudo vpnclient start",
        "Status refresh interval": "状態の更新間隔",
        "Stay in the menu bar when the window is closed": "ウィンドウを閉じたときにメニューバーに常駐する",
        "Stored in the macOS keychain": "macOS キーチェーンに保存",
        "Strength: fair": "強度: 普通",
        "Strength: good": "強度: 良い",
        "Strength: strong": "強度: 強い",
        "Strength: weak": "強度: 弱い",
        "TRAFFIC": "通信量",
        "Target server and virtual hub": "接続先サーバーと仮想ハブ",
        "The HTTP response header is not UTF-8.": "HTTP レスポンスヘッダーが UTF-8 ではありません。",
        "The HTTP response header is too large.": "HTTP レスポンスヘッダーが大きすぎます。",
        "The adapter is managed by the SoftEther VPN Client service and checked on connect.":
            "アダプターは SoftEther VPN Client サービスが管理し、接続時に確認されます。",
        "The built-in connection engine was not found.": "内蔵接続エンジンが見つかりません。",
        "The connection engine was updated; the old background service was stopped and will be restarted on the next connect.":
            "接続エンジンが更新されました。旧バックグラウンドサービスを停止しました。次回の接続時に新しいバージョンが起動します。",
        "The connection is not established.": "接続が確立されていません。",
        "The connection timed out. Check the server, port, hub, user name and password.":
            "接続がタイムアウトしました。サーバー、ポート、ハブ、ユーザー名、パスワードを確認してください。",
        "The connection was established but its status could not be read.": "接続は確立されましたが、状態を読み取れませんでした。",
        "The export passphrase must be at least 8 characters.": "エクスポート用パスフレーズは 8 文字以上にしてください。",
        "The file will not contain passwords. You will be asked on first connect after import.":
            "ファイルにはパスワードが含まれません。インポート後の初回接続時に確認を求められます。",
        "The fingerprint is saved and the connection starts only after you confirm it. Cancelling sends no password.":
            "確認後にフィンガープリントが保存され、接続が開始されます。キャンセル時はパスワードを送信しません。",
        "The first connection asks for administrator authorization to start the system service that manages utun and routes.":
            "初回接続時に、utun とルートを管理するシステムサービスのインストールに一度だけ管理者認証が必要です。",
        "The local profile, keychain password and VPN Client account will be removed.":
            "ローカル設定、キーチェーンのパスワード、VPN Client アカウントが削除されます。",
        "The new password must be 1-255 bytes.": "新パスワードは 1～255 バイトで入力してください。",
        "The new password must differ from the old one.": "新しいパスワードは旧パスワードと異なる必要があります。",
        "The new passwords do not match.": "新しいパスワードが一致しません。",
        "The official macOS client is an older Intel build, and recent macOS versions may not create its TAP adapter. Changing the server password does not require this service.":
            "公式 macOS クライアントは古いインテル版で、最近の macOS では TAP アダプターを作成できない場合があります。サーバーパスワードの変更にはこのサービスは不要です。",
        "The old password is incorrect, or the user does not exist.": "旧パスワードが正しくないか、ユーザーが存在しません。",
        "The old password is too long.": "旧パスワードが長すぎます。",
        "The passphrase must be at least 8 characters.": "パスフレーズは 8 文字以上にしてください。",
        "The passphrases do not match.": "パスフレーズが一致しません。",
        "The password is sent directly to the server using the SoftEther protocol. Server administrators can disable this feature.":
            "パスワードは SoftEther プロトコルでサーバーに直接送信されます。サーバー管理者はこの機能を無効にできます。",
        "The port must be between 1 and 65535.": "ポートは 1～65535 の範囲で指定してください。",
        "The profile file is damaged or incomplete.": "プロファイルファイルが破損しているか不完全です。",
        "The server address cannot contain spaces.": "サーバーアドレスに空白を含めることはできません。",
        "The server administrator or the user policy does not allow password changes.":
            "サーバー管理者またはユーザーポリシーがパスワード変更を許可していません。",
        "The server certificate could not be read, so the connection was aborted. Check the server address, port and network and try again.":
            "サーバー証明書を読み取れなかったため接続を中止しました。サーバーアドレス、ポート、ネットワークを確認して再試行してください。",
        "The server certificate could not be read.": "サーバー証明書を読み取れませんでした。",
        "The server certificate is not pinned; refusing to connect.": "サーバー証明書が固定されていないため、接続を拒否しました。",
        "The server closed the connection unexpectedly.": "サーバーが予期せず接続を切断しました。",
        "The server hello packet has no random value.": "サーバーの hello パケットに乱数値がありません。",
        "The server refused the connection.": "サーバーが接続を拒否しました。",
        "The server returned an invalid element name.": "サーバーから無効な要素名が返されました。",
        "The server returned an invalid string.": "サーバーから無効な文字列が返されました。",
        "The server returned an oversized structure.": "サーバーからサイズ超過の構造が返されました。",
        "The server returned an oversized value.": "サーバーからサイズ超過の値が返されました。",
        "The server returned truncated data.": "サーバーから切り詰められたデータが返されました。",
        "The virtual hub does not exist.": "仮想ハブが存在しません。",
        "The vpnclient executable was not found.": "vpnclient 実行ファイルが見つかりません。",
        "The vpncmd command timed out.": "vpncmd コマンドがタイムアウトしました。",
        "This connection has no saved password. Enter it to connect now.": "この接続には保存されたパスワードがありません。今すぐ接続するには入力してください。",
        "This connection uses the credential imported from a .vpn file. The old password cannot be recovered; enter it manually.":
            "この接続は .vpn ファイルからインポートした認証情報を使用しています。旧パスワードは復元できないため、手動で入力してください。",
        "This file contains passwords. Enter the passphrase used when exporting.":
            "このファイルにはパスワードが含まれています。エクスポート時に使用したパスフレーズを入力してください。",
        "This is not a SoftEtherMac profile file.": "SoftEtherMac のプロファイルファイルではありません。",
        "This is not a valid SoftEther VPN Client .vpn profile file.":
            "有効な SoftEther VPN Client の .vpn プロファイルファイルではありません。",
        "This profile file is encrypted. Enter its passphrase.": "このプロファイルファイルは暗号化されています。パスフレーズを入力してください。",
        "This removes the local profile, its keychain password and the account in the VPN Client service.":
            "ローカル設定、キーチェーンのパスワード、VPN Client サービスのアカウントが削除されます。",
        "This user does not use password authentication.": "このユーザーはパスワード認証ではありません。",
        "Tokyo Relay": "東京リレー",
        "Total Down": "累計ダウンロード",
        "Total Up": "累計アップロード",
        "Trust and Connect": "信頼して接続",
        "Trust and Continue": "信頼して続行",
        "Trust and Save": "信頼して保存",
        "Trust this server certificate?": "このサーバー証明書を信頼しますか？",
        "Unknown error.": "不明なエラー。",
        "Up": "アップロード",
        "Updated the VPN Client service password": "VPN Client サービスのパスワードを更新しました",
        "Use VPN DNS": "VPN DNS を使用",
        "Use the new password the next time you connect.": "次回の接続から新しいパスワードを使用してください。",
        "User": "ユーザー",
        "User Name": "ユーザー名",
        "User name": "ユーザー名",
        "Username / Password": "ユーザー名 / パスワード",
        "Usually localhost; only a local VPN Client service is supported":
            "通常は localhost。ローカルの VPN Client サービスのみ対応しています",
        "VPN Client service is not running": "VPN Client サービスが実行されていません",
        "VPN Client service started": "VPN Client サービスを開始しました",
        "VPN backend is not ready": "VPN バックエンドの準備ができていません",
        "VPN connections need the SoftEther VPN Client service; password changes do not.":
            "VPN 接続には SoftEther VPN Client サービスが必要です（パスワード変更は不要）。",
        "VPN session established": "VPN 接続が確立されました",
        "VPNCMD PATH": "VPNCMD パス",
        "Verify": "確認",
        "Verify the server certificate": "サーバー証明書を確認",
        "Virtual Adapter": "仮想アダプター",
        "Virtual Hub": "仮想ハブ",
        "When enabled, closing the window hides the Dock icon and keeps the app in the menu bar; reopening from the menu bar restores the Dock icon.":
            "有効にすると、ウィンドウを閉じたときに Dock アイコンを隠してメニューバーで動作し続けます。メニューバーから再度開くと Dock アイコンが戻ります。",
        "Without the passphrase the passwords cannot be recovered.": "パスフレーズがないとパスワードを復元できません。",
        "Wrong passphrase, or the file has been tampered with.": "パスフレーズが正しくないか、ファイルが改ざんされています。",
        "active": "接続中",
        "e.g. Office Network": "例：社内ネットワーク",
        "entries": "件",
        "macOS Client": "macOS クライアント",
        "vpncmd not found": "vpncmd が見つかりません",
        "vpncmd was not found. Install the SoftEther VPN Client or choose vpncmd in Settings.":
            "vpncmd が見つかりません。SoftEther VPN Client をインストールするか、設定で vpncmd を選択してください。",
    ]

    private struct JapanesePattern {
        let regex: NSRegularExpression
        let template: String
        let groups: Int
    }

    private static let japanesePatterns: [JapanesePattern] = {
        let raw: [(String, String, Int)] = [
            (
                "(?s)^The server certificate changed \\(current fingerprint (.*?)…\\)\\. Aborted for safety\\. Verify the certificate in the connection settings first\\.$",
                "サーバー証明書が変更されました（現在のフィンガープリント {0}…）。安全のため中止しました。先に接続設定で証明書を確認してください。", 1
            ),
            (
                "(?s)^The server certificate does not match the pinned fingerprint\\.\\nPinned: (.*?)\\nCurrent: (.*?)\\nPossible man\\-in\\-the\\-middle attack; aborted\\.$",
                "サーバー証明書が固定されたフィンガープリントと一致しません。\n固定値: {0}\n現在値: {1}\n中間者攻撃の可能性があるため中止しました。", 2
            ),
            (
                "(?s)^The background connection service is installed but not responding\\. Check the log or reinstall the service\\.\\nLog: (.*?)\\n(.*?)$",
                "バックグラウンド接続サービスはインストール済みですが応答しません。ログを確認するか、サービスを再インストールしてください。\nログ: {0}\n{1}", 2
            ),
            (
                "(?s)^SHA\\-256 fingerprint:\\n(.*?)\\n\\nSubject: (.*?)\\n\\nCompare this with the value from your server administrator before trusting\\.$",
                "SHA-256 フィンガープリント:\n{0}\n\nサブジェクト: {1}\n\n信頼する前にサーバー管理者から提供された値と比較してください。", 2
            ),
            (
                "(?s)^The background service did not start\\. Check whether administrator authorization was cancelled\\.\\nLog: (.*?)\\n(.*?)$",
                "バックグラウンドサービスが起動しませんでした。管理者認証がキャンセルされたか確認してください。\nログ: {0}\n{1}", 2
            ),
            (
                "(?s)^Could not create the virtual network adapter\\. Verify that the SoftEther adapter driver is installed\\.\\n(.*?)$",
                "仮想ネットワークアダプターを作成できませんでした。SoftEther アダプタードライバーがインストールされているか確認してください。\n{0}", 1
            ),
            (
                "(?s)^The connection timed out \\(status: (.*?)\\)\\. Check the server, port, hub, user name and password\\.$",
                "接続がタイムアウトしました（状態: {0}）。サーバー、ポート、ハブ、ユーザー名、パスワードを確認してください。", 1
            ),
            (
                "(?s)^The SoftEther VPN Client service is not running\\. Start the vpnclient service first\\.\\n(.*?)$",
                "SoftEther VPN Client サービスが実行されていません。先に vpnclient サービスを起動してください。\n{0}", 1
            ),
            (
                "(?s)^The server certificate is not trusted yet \\(SHA\\-256: (.*?)\\)\\. Verify its fingerprint first\\.$",
                "サーバー証明書はまだ信頼されていません（SHA-256: {0}）。先にフィンガープリントを確認してください。", 1
            ),
            (
                "(?s)^First connection: waiting for server certificate fingerprint (.*?)… to be confirmed$",
                "初回接続：サーバー証明書のフィンガープリント {0}… の確認を待っています", 1
            ),
            (
                "(?s)^(.*?) contains a newline or control character and cannot be passed to vpncmd\\.$",
                "{0} に改行または制御文字が含まれているため vpncmd に渡せません。", 1
            ),
            (
                "(?s)^Server password changed, but syncing the local client password failed: (.*?)$",
                "サーバーのパスワードは変更されましたが、ローカルクライアントのパスワード同期に失敗しました：{0}", 1
            ),
            (
                "(?s)^This \\.vpn file uses an unsupported authentication method \\(type (.*?)\\)\\.$",
                "この .vpn ファイルは未対応の認証方式を使用しています（タイプ {0}）。", 1
            ),
            (
                "(?s)^Could not verify the server certificate; connection aborted: (.*?)$",
                "サーバー証明書を検証できませんでした。接続を中止しました：{0}", 1
            ),
            ("(?s)^Could not start the built\\-in connection service\\.\\n(.*?)$", "内蔵接続サービスを開始できませんでした。\n{0}", 1),
            ("(?s)^The built\\-in connection service is unavailable\\.\\n(.*?)$", "内蔵接続サービスを利用できません。\n{0}", 1),
            ("(?s)^“(.*?)” contains a newline or control character\\.$", "“{0}” に改行または制御文字が含まれています。", 1),
            ("(?s)^The server returned unknown value type (.*?)\\.$", "サーバーから未知の値型 {0} が返されました。", 1),
            ("(?s)^Could not start the VPN Client service\\.\\n(.*?)$", "VPN Client サービスを開始できませんでした。\n{0}", 1),
            ("(?s)^Profile file version (.*?) is not supported\\.$", "プロファイルファイルのバージョン {0} には対応していません。", 1),
            ("(?s)^The connection engine command failed\\.\\n(.*?)$", "接続エンジンのコマンドに失敗しました。\n{0}", 1),
            ("(?s)^Skipped auto\\-connect \\(no password\\): (.*?)$", "自動接続をスキップしました（パスワードなし）：{0}", 1),
            ("(?s)^Cancelled server certificate trust: (.*?)$", "サーバー証明書の信頼をキャンセルしました：{0}", 1),
            ("(?s)^Could not create the VPN account\\.\\n(.*?)$", "VPN アカウントを作成できませんでした。\n{0}", 1),
            ("(?s)^Could not read traffic records: (.*?)$", "通信量記録を読み込めませんでした: {0}", 1),
            ("(?s)^Could not save traffic records: (.*?)$", "通信量記録を保存できませんでした：{0}", 1),
            ("(?s)^Could not parse vpncmd output\\.\\n(.*?)$", "vpncmd の出力を解析できませんでした。\n{0}", 1),
            ("(?s)^Could not read local profiles: (.*?)$", "ローカルプロファイルを読み込めませんでした: {0}", 1),
            ("(?s)^Pinned server certificate for (.*?)$", "サーバー証明書を固定しました：{0}", 1),
            ("(?s)^The server returned error (.*?): (.*?)$", "サーバーがエラー {0} を返しました: {1}", 2),
            ("(?s)^The server returned HTTP (.*?)\\.\\n(.*?)$", "サーバーが HTTP {0} を返しました。\n{1}", 2),
            ("(?s)^Service still unavailable: (.*?)$", "サービスを開始しても利用できません：{0}", 1),
            ("(?s)^SoftEther protocol error: (.*?)$", "SoftEther プロトコルエラー: {0}", 1),
            ("(?s)^VPN Client service ready: (.*?)$", "VPN Client サービスに接続しました：{0}", 1),
            ("(?s)^Adopted existing session: (.*?)$", "既存の接続を引き継ぎました：{0}", 1),
            ("(?s)^Could not launch vpncmd: (.*?)$", "vpncmd を起動できません: {0}", 1),
            ("(?s)^Command (.*?) failed \\(exit (.*?)\\)\\.\\n(.*?)$", "コマンド {0} が失敗しました（終了コード {1}）。\n{2}", 3),
            ("(?s)^Could not save profiles: (.*?)$", "接続設定を保存できませんでした：{0}", 1),
            ("(?s)^TLS connection failed: (.*?)$", "TLS 接続に失敗しました: {0}", 1),
            ("(?s)^Imported \\.vpn profile: (.*?)$", "{0} をインポートしました", 1),
            ("(?s)^Backend unavailable: (.*?)$", "バックエンドを利用できません：{0}", 1),
            ("(?s)^Status check failed: (.*?)$", "状態の確認に失敗しました：{0}", 1),
            ("(?s)^Certificate subject: (.*?)$", "証明書のサブジェクト: {0}", 1),
            ("(?s)^VPN Client account: (.*?)$", "VPN Client アカウント: {0}", 1),
            ("(?s)^Connection failed\\.\\n(.*?)$", "接続に失敗しました。\n{0}", 1),
            ("(?s)^Connection failed: (.*?)$", "接続に失敗しました：{0}", 1),
            ("(?s)^Disconnect error: (.*?)$", "切断時にエラーが発生しました：{0}", 1),
            ("(?s)^Imported (.*?) profiles$", "{0} 個の接続をインポートしました", 1),
            ("(?s)^All connections \\((.*?)\\)$", "すべての接続（{0}）", 1),
            ("(?s)^Deleted profile: (.*?)$", "接続設定を削除しました：{0}", 1),
            ("(?s)^SoftEther (.*?) ready$", "SoftEther {0} 準備完了", 1),
            ("(?s)^Keychain error: (.*?)$", "キーチェーンエラー: {0}", 1),
            ("(?s)^Last connected: (.*?)$", "前回の接続: {0}", 1),
            ("(?s)^Session ended: (.*?)$", "接続が切断されました：{0}", 1),
            ("(?s)^Saved profile: (.*?)$", "接続設定を保存しました：{0}", 1),
            ("(?s)^Connecting (.*?) \\((.*?)\\)$", "{0}（{1}）に接続しています", 2),
            ("(?s)^Disconnected: (.*?)$", "切断しました：{0}", 1),
            ("(?s)^Imported from (.*?)$", "{0} からインポート", 1),
            ("(?s)^(.*?) disconnected$", "{0} の接続を切断しました", 1),
            ("(?s)^Connected: (.*?)$", "接続しました：{0}", 1),
            ("(?s)^(.*?) connected$", "{0} に接続しました", 1),
            ("(?s)^Delete “(.*?)”\\?$", "“{0}”を削除しますか？", 1),
            ("(?s)^Session (.*?)$", "今回 {0}", 1),
            ("(?s)^Updated (.*?)$", "更新 {0}", 1),
            ("(?s)^(.*?) copy$", "{0} のコピー", 1),
        ]
        return raw.compactMap { pattern, template, groups in
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
            return JapanesePattern(regex: regex, template: template, groups: groups)
        }
    }()

    private static let traditionalPhrases: [(String, String)] = [
        ("网络适配器", "網路適配器"),
        ("服务器地址", "伺服器位址"),
        ("服务器证书", "伺服器憑證"),
        ("断开连接", "中斷連線"),
        ("虚拟网卡", "虛擬網路卡"),
        ("应用程序", "應用程式"),
        ("操作系统", "作業系統"),
        ("网络协议", "網路協定"),
        ("配置文件", "設定檔"),
        ("网络接口", "網路介面"),
        ("连接时间", "連線時間"),
        ("上传速率", "上傳速率"),
        ("下载速率", "下載速率"),
        ("流量统计", "流量統計"),
        ("累计上传", "累計上傳"),
        ("累计下载", "累計下載"),
        ("网络连接", "網路連線"),
        ("服务器", "伺服器"),
        ("重命名", "重新命名"),
        ("适配器", "適配器"),
        ("状态栏", "選單列"),
        ("菜单栏", "選單列"),
        ("用户名", "使用者名稱"),
        ("数据库", "資料庫"),
        ("默认值", "預設值"),
        ("文件夹", "檔案夾"),
        ("驱动器", "磁碟機"),
        ("工具栏", "工具列"),
        ("设置项", "設定項"),
        ("连接数", "連線數"),
        ("软件", "軟體"),
        ("网络", "網路"),
        ("设置", "設定"),
        ("连接", "連線"),
        ("断开", "中斷"),
        ("文件", "檔案"),
        ("默认", "預設"),
        ("菜单", "選單"),
        ("界面", "介面"),
        ("信息", "資訊"),
        ("数据", "資料"),
        ("日志", "日誌"),
        ("视频", "影片"),
        ("硬件", "硬體"),
        ("质量", "品質"),
        ("屏幕", "螢幕"),
        ("键盘", "鍵盤"),
        ("鼠标", "滑鼠"),
        ("搜索", "搜尋"),
        ("账号", "帳號"),
        ("账户", "帳戶"),
        ("登录", "登入"),
        ("卸载", "解除安裝"),
        ("支持", "支援"),
        ("打印", "列印"),
        ("复制", "複製"),
        ("粘贴", "貼上"),
        ("保存", "儲存"),
        ("加载", "載入"),
        ("浏览", "瀏覽"),
        ("导入", "匯入"),
        ("导出", "匯出"),
        ("创建", "建立"),
        ("上传", "上傳"),
        ("下载", "下載"),
        ("重试", "重試"),
        ("当前", "目前"),
        ("实时", "即時"),
        ("清零", "歸零"),
        ("刷新", "重新整理"),
        ("密钥", "金鑰"),
        ("网卡", "網路卡"),
        ("地址", "位址"),
        ("端口", "連接埠"),
        ("退出", "結束"),
        ("检查", "檢查"),
        ("用户", "使用者"),
        ("密码", "密碼"),
        ("内存", "記憶體"),
        ("进程", "處理程序"),
        ("线程", "執行緒"),
        ("协议", "協定"),
        ("路径", "路徑"),
        ("权限", "權限"),
        ("窗口", "視窗"),
        ("标签", "標籤"),
        ("插件", "外掛"),
        ("缓存", "快取"),
        ("光标", "游標"),
        ("运行", "執行"),
        ("启用", "啟用"),
        ("禁用", "停用"),
        ("配置", "設定"),
        ("选项", "選項"),
        ("确定", "確定"),
        ("属性", "屬性"),
        ("详细", "詳細"),
        ("简单", "簡單"),
        ("证书", "憑證"),
        ("指纹", "指紋"),
        ("隧道", "通道"),
        ("接口", "介面"),
        ("会话", "工作階段"),
        ("状态", "狀態"),
        ("错误", "錯誤"),
        ("警告", "警告"),
    ]

    private static let traditionalChars: [Character: Character] = [
        "与": "與",
        "东": "東",
        "两": "兩",
        "个": "個",
        "为": "為",
        "么": "麼",
        "书": "書",
        "买": "買",
        "于": "於",
        "仅": "僅",
        "从": "從",
        "们": "們",
        "优": "優",
        "会": "會",
        "传": "傳",
        "侧": "側",
        "关": "關",
        "内": "內",
        "写": "寫",
        "决": "決",
        "准": "準",
        "凭": "憑",
        "击": "擊",
        "划": "劃",
        "则": "則",
        "创": "創",
        "删": "刪",
        "务": "務",
        "动": "動",
        "区": "區",
        "协": "協",
        "单": "單",
        "卖": "賣",
        "参": "參",
        "双": "雙",
        "发": "發",
        "变": "變",
        "叶": "葉",
        "号": "號",
        "后": "後",
        "启": "啟",
        "员": "員",
        "响": "響",
        "围": "圍",
        "图": "圖",
        "坏": "壞",
        "处": "處",
        "备": "備",
        "复": "復",
        "头": "頭",
        "实": "實",
        "对": "對",
        "导": "導",
        "将": "將",
        "并": "並",
        "应": "應",
        "开": "開",
        "异": "異",
        "强": "強",
        "当": "當",
        "录": "錄",
        "径": "徑",
        "态": "態",
        "户": "戶",
        "执": "執",
        "拟": "擬",
        "择": "擇",
        "损": "損",
        "换": "換",
        "据": "據",
        "撑": "撐",
        "数": "數",
        "断": "斷",
        "无": "無",
        "旧": "舊",
        "时": "時",
        "显": "顯",
        "暂": "暫",
        "术": "術",
        "机": "機",
        "杂": "雜",
        "权": "權",
        "条": "條",
        "来": "來",
        "构": "構",
        "标": "標",
        "栏": "欄",
        "树": "樹",
        "检": "檢",
        "汇": "匯",
        "没": "沒",
        "测": "測",
        "浏": "瀏",
        "点": "點",
        "状": "狀",
        "独": "獨",
        "环": "環",
        "现": "現",
        "电": "電",
        "盘": "盤",
        "码": "碼",
        "确": "確",
        "称": "稱",
        "签": "簽",
        "类": "類",
        "级": "級",
        "纸": "紙",
        "纹": "紋",
        "线": "線",
        "细": "細",
        "终": "終",
        "经": "經",
        "结": "結",
        "络": "絡",
        "绝": "絕",
        "统": "統",
        "继": "繼",
        "绪": "緒",
        "续": "續",
        "编": "編",
        "网": "網",
        "脚": "腳",
        "节": "節",
        "范": "範",
        "荐": "薦",
        "虚": "虛",
        "补": "補",
        "装": "裝",
        "见": "見",
        "观": "觀",
        "视": "視",
        "览": "覽",
        "计": "計",
        "认": "認",
        "让": "讓",
        "议": "議",
        "记": "記",
        "许": "許",
        "设": "設",
        "访": "訪",
        "证": "證",
        "试": "試",
        "询": "詢",
        "该": "該",
        "详": "詳",
        "语": "語",
        "误": "誤",
        "请": "請",
        "读": "讀",
        "负": "負",
        "责": "責",
        "败": "敗",
        "账": "帳",
        "贴": "貼",
        "贵": "貴",
        "费": "費",
        "赋": "賦",
        "赖": "賴",
        "车": "車",
        "软": "軟",
        "载": "載",
        "较": "較",
        "辑": "輯",
        "输": "輸",
        "达": "達",
        "过": "過",
        "运": "運",
        "这": "這",
        "进": "進",
        "远": "遠",
        "连": "連",
        "选": "選",
        "钥": "鑰",
        "钮": "鈕",
        "链": "鏈",
        "错": "錯",
        "键": "鍵",
        "镜": "鏡",
        "长": "長",
        "门": "門",
        "闭": "閉",
        "问": "問",
        "间": "間",
        "陆": "陸",
        "随": "隨",
        "隐": "隱",
        "页": "頁",
        "顶": "頂",
        "项": "項",
        "须": "須",
        "频": "頻",
        "题": "題",
        "额": "額",
        "驱": "驅",
        "验": "驗",
        "齐": "齊",
    ]

    private static func toTraditional(_ text: String) -> String {
        var result = text
        for (from, to) in traditionalPhrases where result.contains(from) {
            result = result.replacingOccurrences(of: from, with: to)
        }
        return String(
            String.UnicodeScalarView(
                result.unicodeScalars.map { scalar in
                    guard scalar.value >= 0x4E00, scalar.value <= 0x9FFF,
                        let mapped = traditionalChars[Character(scalar)]
                    else { return scalar }
                    return mapped.unicodeScalars.first ?? scalar
                }))
    }
}
