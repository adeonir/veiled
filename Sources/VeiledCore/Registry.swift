/// The managed exclusions, the cached saved bytes with the time they were measured,
/// and the last update check (Unix seconds).
public struct Registry: Equatable, Sendable {
    public var paths: [String]
    public var savedBytes: UInt64?
    public var lastUpdateCheck: Int64?
    public var savedBytesMeasuredAt: Int64?

    public init(paths: [String] = [], savedBytes: UInt64? = nil, lastUpdateCheck: Int64? = nil, savedBytesMeasuredAt: Int64? = nil) {
        self.paths = paths
        self.savedBytes = savedBytes
        self.lastUpdateCheck = lastUpdateCheck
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
        if let value = table["last_update_check"] {
            guard case .int(let number) = value else { throw CoreError("last_update_check must be an integer") }
            lastUpdateCheck = Int64(number)
        }
        if let value = table["saved_bytes_measured_at"] {
            guard case .int(let number) = value, number >= 0 else { throw CoreError("saved_bytes_measured_at must be a non-negative integer") }
            savedBytesMeasuredAt = Int64(number)
        }
    }
}
