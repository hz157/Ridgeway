import Foundation

/// Cumulative traffic counters for one profile.
public struct TrafficTotals: Codable, Equatable, Sendable {
    public var uploadBytes: UInt64
    public var downloadBytes: UInt64
    public var sessionCount: Int
    public var updatedAt: Date?

    public init(
        uploadBytes: UInt64 = 0,
        downloadBytes: UInt64 = 0,
        sessionCount: Int = 0,
        updatedAt: Date? = nil
    ) {
        self.uploadBytes = uploadBytes
        self.downloadBytes = downloadBytes
        self.sessionCount = sessionCount
        self.updatedAt = updatedAt
    }
}

/// One recorded connection session (from the first status poll to disconnect
/// or to the next server-side session).
public struct TrafficSession: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var startedAt: Date
    public var endedAt: Date?
    public var uploadBytes: UInt64
    public var downloadBytes: UInt64

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        endedAt: Date? = nil,
        uploadBytes: UInt64 = 0,
        downloadBytes: UInt64 = 0
    ) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.uploadBytes = uploadBytes
        self.downloadBytes = downloadBytes
    }
}

public struct TrafficRecord: Codable, Equatable, Sendable {
    public var totals: TrafficTotals
    /// Most recent finished sessions, oldest first. Capped by `TrafficTracker.maxSessions`.
    public var sessions: [TrafficSession]
    /// The in-progress session, persisted so restarting the app while connected
    /// resumes from the last backend counter instead of double-counting.
    public var activeSession: TrafficSession?
    public var lastUpload: UInt64?
    public var lastDownload: UInt64?

    public init(
        totals: TrafficTotals = TrafficTotals(),
        sessions: [TrafficSession] = [],
        activeSession: TrafficSession? = nil,
        lastUpload: UInt64? = nil,
        lastDownload: UInt64? = nil
    ) {
        self.totals = totals
        self.sessions = sessions
        self.activeSession = activeSession
        self.lastUpload = lastUpload
        self.lastDownload = lastDownload
    }
}

public struct TrafficStoreDocument: Codable, Sendable {
    public var formatVersion: Int
    /// Profile UUID string -> traffic record.
    public var profiles: [String: TrafficRecord]

    public init(formatVersion: Int = 1, profiles: [String: TrafficRecord] = [:]) {
        self.formatVersion = formatVersion
        self.profiles = profiles
    }
}

/// Accumulates deltas from session counters reported by the backend.
///
/// Backends report bytes since the current VPN session started; counters reset
/// when a session is re-established. `TrafficTracker` turns those counters into
/// persistent per-profile totals and per-session records, and also copes with a
/// counter reset that the app did not observe as a disconnect.
public struct TrafficTracker: Equatable, Sendable {
    public static let maxSessions = 100

    public private(set) var record: TrafficRecord

    public init(record: TrafficRecord = TrafficRecord()) {
        self.record = record
    }

    public var activeSession: TrafficSession? { record.activeSession }

    /// Feeds one status reading. Returns true when the persisted record changed.
    @discardableResult
    public mutating func ingest(upload: UInt64?, download: UInt64?, at: Date = Date()) -> Bool {
        guard upload != nil || download != nil else { return false }
        let hadReading = record.lastUpload != nil || record.lastDownload != nil
        let previousUpload = record.lastUpload ?? 0
        let previousDownload = record.lastDownload ?? 0
        let up = upload ?? previousUpload
        let down = download ?? previousDownload
        var dirty = false

        if hadReading && (up < previousUpload || down < previousDownload) {
            // The backend started a new session without an intervening disconnect.
            finishActiveSession(at: at)
            record.lastUpload = 0
            record.lastDownload = 0
            dirty = true
        }
        if record.activeSession == nil {
            record.activeSession = TrafficSession(startedAt: at)
            dirty = true
        }

        let baseUpload = record.lastUpload ?? 0
        let baseDownload = record.lastDownload ?? 0
        let deltaUp = up >= baseUpload ? up - baseUpload : up
        let deltaDown = down >= baseDownload ? down - baseDownload : down
        if record.lastUpload != up || record.lastDownload != down {
            record.lastUpload = up
            record.lastDownload = down
            dirty = true
        }
        guard deltaUp > 0 || deltaDown > 0 else { return dirty }

        record.totals.uploadBytes += deltaUp
        record.totals.downloadBytes += deltaDown
        record.totals.updatedAt = at
        record.activeSession?.uploadBytes += deltaUp
        record.activeSession?.downloadBytes += deltaDown
        return true
    }

    /// Ends the active session (disconnect, session end, or app teardown).
    @discardableResult
    public mutating func endSession(at: Date = Date()) -> TrafficSession? {
        let finished = finishActiveSession(at: at)
        record.lastUpload = nil
        record.lastDownload = nil
        return finished
    }

    private mutating func finishActiveSession(at: Date) -> TrafficSession? {
        guard var session = record.activeSession else { return nil }
        record.activeSession = nil
        session.endedAt = at
        record.totals.sessionCount += 1
        record.totals.updatedAt = at
        record.sessions.append(session)
        if record.sessions.count > Self.maxSessions {
            record.sessions.removeFirst(record.sessions.count - Self.maxSessions)
        }
        return session
    }

    public mutating func reset() {
        record = TrafficRecord()
    }
}

/// Instantaneous transfer rate derived from two consecutive backend readings.
public struct TrafficRate: Equatable, Sendable {
    public var uploadBytesPerSecond: Double
    public var downloadBytesPerSecond: Double
    public var updatedAt: Date

    public init(uploadBytesPerSecond: Double = 0, downloadBytesPerSecond: Double = 0, updatedAt: Date = Date()) {
        self.uploadBytesPerSecond = uploadBytesPerSecond
        self.downloadBytesPerSecond = downloadBytesPerSecond
        self.updatedAt = updatedAt
    }
}

/// Computes the rate between status polls. Counters are per VPN session; a
/// decrease means the backend reconnected and the new value is the delta.
public struct TrafficRateMeter: Equatable, Sendable {
    private var previousUpload: UInt64?
    private var previousDownload: UInt64?
    private var previousAt: Date?

    public init() {}

    @discardableResult
    public mutating func ingest(upload: UInt64?, download: UInt64?, at: Date = Date()) -> TrafficRate? {
        guard let upload, let download else { return nil }
        defer {
            previousUpload = upload
            previousDownload = download
            previousAt = at
        }
        guard let prevUpload = previousUpload,
            let prevDownload = previousDownload,
            let prevAt = previousAt
        else {
            return TrafficRate(uploadBytesPerSecond: 0, downloadBytesPerSecond: 0, updatedAt: at)
        }
        let interval = at.timeIntervalSince(prevAt)
        guard interval > 0 else { return nil }
        let deltaUp = upload >= prevUpload ? upload - prevUpload : upload
        let deltaDown = download >= prevDownload ? download - prevDownload : download
        return TrafficRate(
            uploadBytesPerSecond: Double(deltaUp) / interval,
            downloadBytesPerSecond: Double(deltaDown) / interval,
            updatedAt: at
        )
    }

    public mutating func reset() {
        previousUpload = nil
        previousDownload = nil
        previousAt = nil
    }
}

/// Stores traffic records in Application Support next to profiles.json.
public final class TrafficStore {
    public let directory: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(directory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        self.directory = directory ?? ProfileStore.defaultDirectory(fileManager: fileManager)
        self.encoder = JSONCoding.makeEncoder(prettyPrinted: true)
        self.decoder = JSONCoding.makeDecoder()
    }

    public var fileURL: URL {
        directory.appendingPathComponent("traffic.json")
    }

    public func load() throws -> [UUID: TrafficRecord] {
        guard fileManager.fileExists(atPath: fileURL.path) else { return [:] }
        let data = try Data(contentsOf: fileURL)
        let document = try decoder.decode(TrafficStoreDocument.self, from: data)
        var result: [UUID: TrafficRecord] = [:]
        for (key, record) in document.profiles {
            guard let id = UUID(uuidString: key) else { continue }
            result[id] = record
        }
        return result
    }

    public func save(_ records: [UUID: TrafficRecord]) throws {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        var keyed: [String: TrafficRecord] = [:]
        for (id, record) in records {
            keyed[id.uuidString] = record
        }
        let document = TrafficStoreDocument(profiles: keyed)
        let data = try encoder.encode(document)
        try data.write(to: fileURL, options: [.atomic])
        try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}
