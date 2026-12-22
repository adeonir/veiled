/// The managed exclusions and the cached saved bytes with the time they were measured
/// (Unix seconds). `linkedTargets` holds the folders that left the managed list because a
/// link replaced the registered path, and that can still be out of the backup.
public struct Registry: Equatable, Sendable {
    public var paths: [String]
    public var savedBytes: UInt64?
    public var savedBytesMeasuredAt: Int64?
    public var linkedTargets: [String] = []

    public init(paths: [String] = [], savedBytes: UInt64? = nil, savedBytesMeasuredAt: Int64? = nil) {
        self.paths = paths
        self.savedBytes = savedBytes
        self.savedBytesMeasuredAt = savedBytesMeasuredAt
    }

    init(table: [String: Value]) throws {
        guard case .array(let items)? = table["paths"] else { throw CoreError("paths must be an array of strings") }
        paths = try items.map {
            guard case .string(let text) = $0 else { throw CoreError("paths must be an array of strings") }
            return text
        }
        if let value = table["saved_bytes"] {
            guard case .int(let number) = value, number >= 0 else { throw CoreError("saved_bytes must be a non-negative integer") }
            savedBytes = UInt64(number)
        }
        if let value = table["saved_bytes_measured_at"] {
            guard case .int(let number) = value, number >= 0 else { throw CoreError("saved_bytes_measured_at must be a non-negative integer") }
            savedBytesMeasuredAt = Int64(number)
        }
        if let value = table["linked_targets"] {
            let problem = CoreError("linked_targets must be an array of strings")
            guard case .array(let items) = value else { throw problem }
            linkedTargets = try items.map {
                guard case .string(let text) = $0 else { throw problem }
                return text
            }
        }
    }

    /// The linked targets that still need a decision: folders that exist, that are not managed,
    /// and whose attribute is set or cannot be read.
    public var pendingLinkedTargets: [String] {
        let managed = Set(paths)
        return linkedTargets.filter {
            !managed.contains($0) && ArtifactScanner.isRealDirectory($0) && TimeMachine.exclusion(of: $0) != .included
        }
    }
}
