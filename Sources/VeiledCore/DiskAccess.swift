import Foundation

public enum DiskAccessStatus: Sendable, Equatable {
    case granted
    case missing
}

public enum DiskAccess {
    /// A directory only readable with full disk access.
    public static let defaultProbe = URL(fileURLWithPath: "/Library/Application Support/com.apple.TCC")

    /// A permission refusal reports `.missing`; it never throws, so a scan is not failed by the
    /// check. A probe that does not exist proves nothing and counts as `.granted`.
    /// `VEILED_DISK_ACCESS` set to `granted` or `missing` replaces the probe.
    public static func check(
        probe: URL = defaultProbe, environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> DiskAccessStatus {
        switch environment["VEILED_DISK_ACCESS"] {
        case "granted": return .granted
        case "missing": return .missing
        default: break
        }
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: probe.path)
            return .granted
        } catch let error as NSError {
            let posix = (error.userInfo[NSUnderlyingErrorKey] as? NSError).flatMap { $0.domain == NSPOSIXErrorDomain ? Int32($0.code) : nil }
            let refused = error.code == NSFileReadNoPermissionError
                || posix == EPERM || posix == EACCES
                || (error.domain == NSPOSIXErrorDomain && (error.code == Int(EPERM) || error.code == Int(EACCES)))
            return refused ? .missing : .granted
        }
    }
}
