import Foundation
import Testing

@testable import SoftEtherCore

struct TrafficTests {
    @Test func accumulatesDeltasAcrossPolls() {
        var tracker = TrafficTracker()
        let t0 = Date(timeIntervalSince1970: 1_000)
        let first = tracker.ingest(upload: 100, download: 500, at: t0)
        #expect(first)
        #expect(tracker.record.totals.uploadBytes == 100)
        #expect(tracker.record.totals.downloadBytes == 500)
        // Same counters again: no double counting.
        let unchanged = tracker.ingest(upload: 100, download: 500, at: t0.addingTimeInterval(2))
        #expect(!unchanged)
        #expect(tracker.record.totals.uploadBytes == 100)
        // Delta only.
        let changed = tracker.ingest(upload: 150, download: 900, at: t0.addingTimeInterval(4))
        #expect(changed)
        #expect(tracker.record.totals.uploadBytes == 150)
        #expect(tracker.record.totals.downloadBytes == 900)
        #expect(tracker.activeSession?.uploadBytes == 150)
        #expect(tracker.record.sessions.isEmpty)
    }

    @Test func counterResetWithoutDisconnectStartsNewSession() {
        var tracker = TrafficTracker()
        let t0 = Date(timeIntervalSince1970: 2_000)
        _ = tracker.ingest(upload: 100, download: 500, at: t0)
        // Backend session reconnected: counters restart from zero and grow to 30/80.
        let reset = tracker.ingest(upload: 30, download: 80, at: t0.addingTimeInterval(10))
        #expect(reset)
        #expect(tracker.record.totals.uploadBytes == 130)
        #expect(tracker.record.totals.downloadBytes == 580)
        #expect(tracker.record.sessions.count == 1)
        #expect(tracker.record.sessions[0].uploadBytes == 100)
        #expect(tracker.record.sessions[0].downloadBytes == 500)
        #expect(tracker.activeSession?.uploadBytes == 30)
        #expect(tracker.activeSession?.downloadBytes == 80)
    }

    @Test func endSessionFinalizesAndNextSessionStartsFresh() {
        var tracker = TrafficTracker()
        let t0 = Date(timeIntervalSince1970: 3_000)
        _ = tracker.ingest(upload: 10, download: 20, at: t0)
        let ended = tracker.endSession(at: t0.addingTimeInterval(5))
        #expect(ended?.uploadBytes == 10)
        #expect(ended?.downloadBytes == 20)
        #expect(ended?.endedAt == t0.addingTimeInterval(5))
        #expect(tracker.record.totals.sessionCount == 1)
        #expect(tracker.record.sessions.count == 1)
        // Ending twice does not duplicate.
        let duplicateEnd = tracker.endSession()
        #expect(duplicateEnd == nil)
        #expect(tracker.record.sessions.count == 1)

        _ = tracker.ingest(upload: 15, download: 25, at: t0.addingTimeInterval(20))
        #expect(tracker.record.totals.uploadBytes == 25)
        #expect(tracker.record.totals.downloadBytes == 45)
        #expect(tracker.record.sessions.count == 1)
    }

    @Test func rateMeterComputesPerSecondAndHandlesCounterReset() {
        var meter = TrafficRateMeter()
        let t0 = Date(timeIntervalSince1970: 5_000)
        let first = meter.ingest(upload: 1_000, download: 2_000, at: t0)
        #expect(first?.uploadBytesPerSecond == 0)
        #expect(first?.downloadBytesPerSecond == 0)

        let second = meter.ingest(
            upload: 1_000 + 2_048, download: 2_000 + 4_096,
            at: t0.addingTimeInterval(2))
        #expect(second?.uploadBytesPerSecond == 1_024)
        #expect(second?.downloadBytesPerSecond == 2_048)

        // New backend session: counters restart from zero.
        let third = meter.ingest(upload: 512, download: 1_024, at: t0.addingTimeInterval(3))
        #expect(third?.uploadBytesPerSecond == 512)
        #expect(third?.downloadBytesPerSecond == 1_024)
    }

    @Test func servicePlistContainsDaemonArgumentsAndEscapesXML() {
        let plist = SeconServicePlist.build(
            executablePath: "/Library/Application Support/SoftEtherMac/secon",
            configPath: "/Users/a&b/Library/Application Support/SoftEtherMac/secon/config.toml",
            socketPath: "/Users/a&b/Library/Application Support/SoftEtherMac/secon/secon.sock",
            logPath: "/Users/a&b/Library/Application Support/SoftEtherMac/secon/daemon.log"
        )
        #expect(plist.contains("<string>\(SeconServicePlist.label)</string>"))
        #expect(plist.contains("<string>/Library/Application Support/SoftEtherMac/secon</string>"))
        #expect(plist.contains("<string>daemon</string>"))
        #expect(plist.contains("<string>--config</string>"))
        #expect(plist.contains("<string>--socket</string>"))
        #expect(plist.contains("a&amp;b"))
        #expect(plist.contains("<key>KeepAlive</key>"))
        #expect(plist.contains("<key>RunAtLoad</key>"))

        let object =
            try? PropertyListSerialization.propertyList(
                from: Data(plist.utf8), options: [], format: nil
            ) as? [String: Any]
        #expect(object?["Label"] as? String == SeconServicePlist.label)
        #expect(
            object?["ProgramArguments"] as? [String] == [
                SeconServicePlist.installedExecutablePath,
                "daemon",
                "--config",
                "/Users/a&b/Library/Application Support/SoftEtherMac/secon/config.toml",
                "--socket",
                "/Users/a&b/Library/Application Support/SoftEtherMac/secon/secon.sock",
            ])
        #expect(object?["KeepAlive"] as? Bool == true)
        #expect(object?["RunAtLoad"] as? Bool == true)
    }

    @Test func restartResumesFromPersistedCountersWithoutDoubleCounting() {
        var tracker = TrafficTracker()
        let t0 = Date(timeIntervalSince1970: 3_500)
        _ = tracker.ingest(upload: 100, download: 500, at: t0)
        let persisted = tracker.record
        // Simulate app restart while the VPN session is still alive.
        var resumed = TrafficTracker(record: persisted)
        _ = resumed.ingest(upload: 150, download: 900, at: t0.addingTimeInterval(30))
        #expect(resumed.record.totals.uploadBytes == 150)
        #expect(resumed.record.totals.downloadBytes == 900)
        #expect(resumed.activeSession?.uploadBytes == 150)
        #expect(resumed.activeSession?.downloadBytes == 900)
        #expect(resumed.record.sessions.isEmpty)
    }

    @Test func storeRoundTripAndPermissions() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SoftEtherMacTraffic-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = TrafficStore(directory: directory)
        let id = UUID()
        let record = TrafficRecord(
            totals: TrafficTotals(
                uploadBytes: 1_024, downloadBytes: 2_048, sessionCount: 3,
                updatedAt: Date(timeIntervalSince1970: 4_000)),
            sessions: [
                TrafficSession(
                    startedAt: Date(timeIntervalSince1970: 3_000),
                    endedAt: Date(timeIntervalSince1970: 3_600),
                    uploadBytes: 512, downloadBytes: 1_024)
            ]
        )
        try store.save([id: record])
        let loaded = try store.load()
        #expect(loaded[id] == record)
        let attributes = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)
        let permissions = attributes[.posixPermissions] as? NSNumber
        #expect(permissions?.intValue == 0o600)
    }

    @Test func profileDecodeDefaultsToSplitTunnelAndNoDNSTakeover() throws {
        let json = """
            {"id":"11111111-2222-3333-4444-555555555555","name":"Office","host":"vpn.example.com","port":443,
             "hub":"VPN","username":"alice","authType":"password","nicName":"VPN","autoConnect":false,
             "rememberPassword":true,"notes":"","createdAt":0,"accountName":"MacClient-11111111"}
            """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let profile = try decoder.decode(VPNProfile.self, from: Data(json.utf8))
        #expect(profile.routeAllTraffic == false)
        #expect(profile.useVPNDNS == false)
    }
}
