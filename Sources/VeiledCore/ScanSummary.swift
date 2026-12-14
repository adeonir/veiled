import Foundation

/// The summary of the last completed scan, as the state file holds it: when the
/// scan finished, how many exclusions it applied and returned to the backup, and
/// the error when the scan had one.
public struct ScanSummary: Equatable, Sendable {
    public let date: Date
    public let applied: Int
    public let returned: Int
    public let error: String?

    public init(date: Date, applied: Int, returned: Int, error: String? = nil) {
        self.date = date
        self.applied = applied
        self.returned = returned
        self.error = error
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
    }
}
