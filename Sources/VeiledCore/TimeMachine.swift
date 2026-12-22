import Foundation

public enum TimeMachine {
    static let attributeName = "com.apple.metadata:com_apple_backup_excludeItem"

    // Binary plist (bplist00) holding the string "com.apple.backupd", as tmutil writes it.
    static let attributeValue: [UInt8] = [
        0x62, 0x70, 0x6C, 0x69, 0x73, 0x74, 0x30, 0x30, 0x5F, 0x10, 0x11, 0x63, 0x6F, 0x6D, 0x2E, 0x61,
        0x70, 0x70, 0x6C, 0x65, 0x2E, 0x62, 0x61, 0x63, 0x6B, 0x75, 0x70, 0x64, 0x08, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1C,
    ]

    /// Excludes the path from Time Machine, replacing any existing value.
    public static func add(_ path: String) throws {
        guard setxattr(path, attributeName, attributeValue, attributeValue.count, 0, 0) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    /// Returns the path to the backup. An absent attribute counts as success.
    public static func remove(_ path: String) throws {
        guard removexattr(path, attributeName, 0) == 0 else {
            let code = errno
            if code == ENOATTR { return }
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
    }

    /// The attribute's bytes as they stand, or nil when the path has none.
    static func attribute(of path: String) -> [UInt8]? {
        let size = getxattr(path, attributeName, nil, 0, 0, 0)
        guard size >= 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        return getxattr(path, attributeName, &buffer, size, 0, 0) == size ? buffer : nil
    }

    /// Puts back what `attribute(of:)` read. Best effort: it runs while another error is reported.
    static func restore(_ value: [UInt8]?, at path: String) {
        if let value {
            _ = setxattr(path, attributeName, value, value.count, 0, 0)
        } else {
            _ = removexattr(path, attributeName, 0)
        }
    }

    /// True only when the attribute holds exactly the backupd value.
    public static func isExcluded(_ path: String) -> Bool {
        let size = getxattr(path, attributeName, nil, 0, 0, 0)
        guard size == attributeValue.count else { return false }
        var buffer = [UInt8](repeating: 0, count: size)
        let read = getxattr(path, attributeName, &buffer, size, 0, 0)
        return read == size && buffer == attributeValue
    }

    enum Exclusion {
        case excluded, included
        /// The system denied the read, so the attribute can be set.
        case unreadable
    }

    /// Tells a folder without the exclusion from one whose attribute the process may not read.
    static func exclusion(of path: String) -> Exclusion {
        if isExcluded(path) { return .excluded }
        guard getxattr(path, attributeName, nil, 0, 0, 0) < 0 else { return .included }
        return errno == EPERM || errno == EACCES ? .unreadable : .included
    }

    /// Excludes every path, returning one result per path in the order received.
    public static func add(_ paths: [String]) -> [Result<Void, any Error>] {
        paths.map { path in Result { try add(path) } }
    }

    /// Removes every path's exclusion, returning one result per path in the order received.
    public static func remove(_ paths: [String]) -> [Result<Void, any Error>] {
        paths.map { path in Result { try remove(path) } }
    }
}
