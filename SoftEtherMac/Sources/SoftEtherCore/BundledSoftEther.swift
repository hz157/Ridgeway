import Foundation

/// The official SoftEther tools are bundled inside the app, but `vpnclient` writes
/// its config next to its executable. Copy them to a writable Application Support
/// directory before launching the legacy backend so the app bundle stays immutable.
public enum BundledSoftEther {
    public static func prepare() -> URL? {
        let fileManager = FileManager.default
        guard
            let resource = Bundle.main.resourceURL?
                .appendingPathComponent("backend/softether", isDirectory: true),
            fileManager.fileExists(atPath: resource.appendingPathComponent("vpncmd").path)
        else {
            return nil
        }

        let base: URL
        if let override = ProcessInfo.processInfo.environment["SOFTETHERMAC_SUPPORT_DIR"], !override.isEmpty {
            base = URL(fileURLWithPath: (override as NSString).expandingTildeInPath, isDirectory: true)
        } else {
            let support =
                fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
            base = support.appendingPathComponent("SoftEtherMac", isDirectory: true)
        }
        let destination =
            base
            .appendingPathComponent("softether", isDirectory: true)
        let executable = destination.appendingPathComponent("vpncmd")

        if fileManager.isExecutableFile(atPath: executable.path),
            sameSize(resource.appendingPathComponent("vpncmd"), executable)
        {
            return executable
        }
        do {
            try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
            for name in ["vpncmd", "vpnclient", "libcedar.dylib", "libmayaqua.dylib", "hamcore.se2", "LICENSE"] {
                let source = resource.appendingPathComponent(name)
                guard fileManager.fileExists(atPath: source.path) else { continue }
                let target = destination.appendingPathComponent(name)
                if fileManager.fileExists(atPath: target.path) {
                    try fileManager.removeItem(at: target)
                }
                try fileManager.copyItem(at: source, to: target)
            }
            try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: destination.path)
            return executable
        } catch {
            return nil
        }
    }

    private static func sameSize(_ lhs: URL, _ rhs: URL) -> Bool {
        guard let a = fileSize(lhs), let b = fileSize(rhs) else { return false }
        return a == b
    }

    private static func fileSize(_ url: URL) -> Int64? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
            let size = attributes[.size] as? NSNumber
        else { return nil }
        return size.int64Value
    }
}
