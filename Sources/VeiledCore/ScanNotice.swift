import Foundation

/// The system notification a completed scan produces: a failure notice when the
/// scan failed, a changes notice when it excluded or returned folders, and none
/// when nothing changed.
public struct ScanNotice: Equatable, Sendable {
    public let title: String
    public let body: String

    public init?(summary: ScanSummary) {
        title = "Veiled"
        if summary.error != nil {
            body = "The daily scan failed. Open Veiled to check permissions."
            return
        }
        let excluded = Self.phrase(summary.applied, "excluded from the backup")
        let returned = Self.phrase(summary.returned, "returned to the backup")
        switch (summary.applied > 0, summary.returned > 0) {
        case (false, false): return nil
        case (true, false): body = "\(excluded)."
        case (false, true): body = "\(returned)."
        case (true, true): body = "\(excluded); \(returned)."
        }
    }

    private static func phrase(_ count: Int, _ action: String) -> String {
        "\(count) \(count == 1 ? "folder" : "folders") \(action)"
    }
}
