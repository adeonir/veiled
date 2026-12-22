import Foundation

public struct ScanSummary: Equatable, Sendable {
    public struct Folder: Equatable, Sendable {
        public let path: String
        public let bytes: UInt64

        public init(path: String, bytes: UInt64) {
            self.path = path
            self.bytes = bytes
        }
    }

    public let date: Date
    public let applied: Int
    public let returned: Int
    public let error: String?
    /// Empty when the scan stopped before it changed folders.
    public let failures: [Reconfirmation.Failure]
    /// The folders the scan left out of the backup, new or reapplied.
    public let excludedFromBackup: [Folder]
    public let includedInBackup: [Folder]

    public init(
        date: Date, applied: Int, returned: Int, error: String? = nil,
        failures: [Reconfirmation.Failure] = [],
        excludedFromBackup: [Folder] = [], includedInBackup: [Folder] = []
    ) {
        self.date = date
        self.applied = applied
        self.returned = returned
        self.error = error
        self.failures = failures
        self.excludedFromBackup = excludedFromBackup
        self.includedInBackup = includedInBackup
    }

    public init(date: Date, applied: ScanRunner.Applied) {
        let folders = { (paths: [String]) in
            paths.map { Folder(path: $0, bytes: applied.folderBytes[$0] ?? 0) }
        }
        self.init(
            date: date,
            applied: applied.excluded.count + applied.reapplied.count,
            returned: applied.returned.count,
            error: Self.errorText(for: applied.failures),
            failures: applied.failures,
            excludedFromBackup: folders(applied.excluded + applied.reapplied),
            includedInBackup: folders(applied.returned))
    }

    public static func errorText(for failures: [Reconfirmation.Failure]) -> String? {
        failures.isEmpty ? nil : failures.map(\.message).joined(separator: "; ")
    }

    init(table: [String: Value]) throws {
        guard case .int(let time)? = table["finished_at"], time >= 0 else {
            throw CoreError("finished_at must be a non-negative integer")
        }
        date = Date(timeIntervalSince1970: TimeInterval(time))
        guard case .int(let applied)? = table["applied"], applied >= 0 else {
            throw CoreError("applied must be a non-negative integer")
        }
        self.applied = applied
        guard case .int(let returned)? = table["returned"], returned >= 0 else {
            throw CoreError("returned must be a non-negative integer")
        }
        self.returned = returned
        if let value = table["error"] {
            guard case .string(let text) = value else { throw CoreError("error must be a string") }
            error = text
        } else {
            error = nil
        }
        failures = try Self.failures(table["failures"]) ?? Self.legacyFailures(inErrorText: error)
        excludedFromBackup = try Self.folders(table["excluded_from_backup"], key: "excluded_from_backup")
        includedInBackup = try Self.folders(table["included_in_backup"], key: "included_in_backup")
    }

    private static func folders(_ value: Value?, key: String) throws -> [Folder] {
        guard let value else { return [] }
        let problem = CoreError("\(key) must be an array of objects with a path and a non-negative byte count")
        guard case .array(let items) = value else { throw problem }
        return try items.map { item in
            guard case .table(let fields) = item,
                  case .string(let path)? = fields["path"],
                  case .int(let bytes)? = fields["bytes"], bytes >= 0 else { throw problem }
            return Folder(path: path, bytes: UInt64(bytes))
        }
    }

    private static func failures(_ value: Value?) throws -> [Reconfirmation.Failure]? {
        guard let value else { return nil }
        let problem = CoreError("failures must be an array of objects with a path and a reason")
        guard case .array(let items) = value else { throw problem }
        return try items.map { item in
            guard case .table(let fields) = item,
                  case .string(let path)? = fields["path"],
                  case .string(let reason)? = fields["reason"] else { throw problem }
            return Reconfirmation.Failure(path: path, reason: reason)
        }
    }

    private static func legacyFailures(inErrorText error: String?) -> [Reconfirmation.Failure] {
        guard let error, error.hasPrefix("/") else { return [] }
        var failures: [Reconfirmation.Failure] = []
        for part in error.dropFirst().components(separatedBy: "; /") {
            guard let separator = part.range(of: ": ") else { return [] }
            let path = "/" + part[..<separator.lowerBound]
            guard !path.hasSuffix(".json"), !path.hasSuffix(".toml") else { return [] }
            failures.append(.init(path: path, reason: String(part[separator.upperBound...])))
        }
        return failures
    }

    var jsonObject: [String: Any] {
        var object: [String: Any] = [
            "finished_at": Int(date.timeIntervalSince1970),
            "applied": applied,
            "returned": returned,
            "excluded_from_backup": excludedFromBackup.map { ["path": $0.path, "bytes": $0.bytes] },
            "included_in_backup": includedInBackup.map { ["path": $0.path, "bytes": $0.bytes] },
        ]
        if let error {
            object["error"] = error
            object["failures"] = failures.map { ["path": $0.path, "reason": $0.reason] }
        }
        return object
    }
}
