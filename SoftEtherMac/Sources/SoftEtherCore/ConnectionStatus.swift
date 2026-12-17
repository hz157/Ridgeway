import Foundation

public struct VPNConnectionInfo: Equatable, Sendable {
    public var connectedAt: Date?
    public var sessionStatus: String?
    public var sessionName: String?
    public var serverName: String?
    public var serverIP: String?
    public var clientIP: String?
    public var subnetMask: String?
    public var defaultGateway: String?
    public var dnsServers: [String]
    public var encryption: String?
    public var uploadBytes: UInt64?
    public var downloadBytes: UInt64?
    public var raw: [String: String]

    public init(
        connectedAt: Date? = nil,
        sessionStatus: String? = nil,
        sessionName: String? = nil,
        serverName: String? = nil,
        serverIP: String? = nil,
        clientIP: String? = nil,
        subnetMask: String? = nil,
        defaultGateway: String? = nil,
        dnsServers: [String] = [],
        encryption: String? = nil,
        uploadBytes: UInt64? = nil,
        downloadBytes: UInt64? = nil,
        raw: [String: String] = [:]
    ) {
        self.connectedAt = connectedAt
        self.sessionStatus = sessionStatus
        self.sessionName = sessionName
        self.serverName = serverName
        self.serverIP = serverIP
        self.clientIP = clientIP
        self.subnetMask = subnetMask
        self.defaultGateway = defaultGateway
        self.dnsServers = dnsServers
        self.encryption = encryption
        self.uploadBytes = uploadBytes
        self.downloadBytes = downloadBytes
        self.raw = raw
    }
}

public enum VPNConnectionState: Equatable, Sendable {
    case disconnected
    case preparing
    case connecting
    case connected(VPNConnectionInfo)
    case disconnecting
    case failed(String)

    public var isBusy: Bool {
        switch self {
        case .preparing, .connecting, .disconnecting:
            return true
        default:
            return false
        }
    }

    public var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }

    public var isFailed: Bool {
        if case .failed = self { return true }
        return false
    }

    public var info: VPNConnectionInfo? {
        if case .connected(let info) = self { return info }
        return nil
    }
}

public enum BackendEngine: String, Equatable, Sendable {
    case vpncmd
    case secon
}

public struct BackendAvailability: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case ready(version: String)
        case executableMissing
        case serviceStopped
        case error(String)
    }

    public var state: State
    public var vpncmdPath: String?
    public var vpnclientPath: String?
    public var endpoint: String
    public var engine: BackendEngine

    public init(
        state: State,
        vpncmdPath: String?,
        vpnclientPath: String?,
        endpoint: String,
        engine: BackendEngine = .vpncmd
    ) {
        self.state = state
        self.vpncmdPath = vpncmdPath
        self.vpnclientPath = vpnclientPath
        self.endpoint = endpoint
        self.engine = engine
    }

    public var isReady: Bool {
        if case .ready = state { return true }
        return false
    }

    public var summary: String {
        switch state {
        case .ready(let version):
            return version.isEmpty
                ? L10n.s("SoftEther 客户端服务可用", "SoftEther client service ready")
                : L10n.s("SoftEther \(version) 已就绪", "SoftEther \(version) ready")
        case .executableMissing:
            return L10n.s("未找到 vpncmd", "vpncmd not found")
        case .serviceStopped:
            return L10n.s("VPN Client 服务未运行", "VPN Client service is not running")
        case .error(let message):
            return message
        }
    }
}
