import Foundation

public enum VPNStatusParser {
    private static let aliases: [String: [String]] = [
        "sessionStatus": ["Session Status", "会话状态", "工作阶段状态", "連線狀態"],
        "serverName": ["Server Name", "服务器名", "伺服器名稱"],
        "serverPort": ["Port Number", "端口号", "連接埠號碼"],
        "encryption": ["Encryption", "加密", "加密方式"],
        "sessionName": ["Session Name", "会话名称", "工作階段名稱"],
        "connectedAt": ["Connection Started at", "连接开始时间", "連線開始時間"],
        "upload": ["Outgoing Data Size", "输出数据量", "傳出資料量"],
        "download": ["Incoming Data Size", "输入数据量", "傳入資料量"],
        "serverProduct": ["Server Product Name", "服务器产品名", "伺服器產品名稱"],
        "serverVersion": ["Server Version", "服务器版本", "伺服器版本"],
        "serverBuild": ["Server Build", "服务器构建", "伺服器組建"],
        "tcpCount": ["Number of TCP Connections", "TCP 连接数", "TCP 連線數"],
        "underlay": ["Physical Underlay Protocol", "物理底层协议", "實體底層通訊協定"],
    ]

    public static func parse(_ csv: String) -> VPNConnectionInfo {
        let values = CSVParser.twoColumnDictionary(csv)

        func value(_ key: String) -> String? {
            for alias in aliases[key] ?? [] {
                if let v = values[alias], !v.isEmpty, v != "-" { return v }
            }
            return nil
        }

        let status = value("sessionStatus")
        let encryption = value("encryption")

        return VPNConnectionInfo(
            connectedAt: nil,
            sessionStatus: status,
            serverName: value("serverName"),
            serverIP: nil,
            clientIP: nil,
            subnetMask: nil,
            defaultGateway: nil,
            dnsServers: [],
            encryption: encryption,
            uploadBytes: parseSize(value("upload")),
            downloadBytes: parseSize(value("download")),
            raw: values
        )
    }

    public static func isConnected(_ csv: String) -> Bool {
        let values = CSVParser.twoColumnDictionary(csv)
        for alias in aliases["sessionStatus"] ?? [] {
            if let status = values[alias] {
                let normalized = status.lowercased()
                if normalized.contains("completed") || normalized.contains("established")
                    || status.contains("已完成") || status.contains("已建立")
                {
                    return true
                }
            }
        }
        return false
    }

    /// SoftEther renders sizes with binary units, e.g. "1.5 MB".
    public static func parseSize(_ text: String?) -> UInt64? {
        guard var text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        text = text.replacingOccurrences(of: "bytes", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "字节", with: "")
            .trimmingCharacters(in: .whitespaces)
        let units: [(String, Double)] = [
            ("TB", 1_099_511_627_776),
            ("GB", 1_073_741_824),
            ("MB", 1_048_576),
            ("KB", 1_024),
            ("B", 1),
        ]
        for (unit, multiplier) in units {
            if text.uppercased().hasSuffix(unit) {
                let number = text.dropLast(unit.count).trimmingCharacters(in: .whitespaces)
                    .replacingOccurrences(of: ",", with: "")
                guard let value = Double(number) else { return nil }
                return UInt64(value * multiplier)
            }
        }
        let numeric = text.replacingOccurrences(of: ",", with: "")
        return UInt64(numeric)
    }
}
