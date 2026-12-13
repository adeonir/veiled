import Foundation

public enum DiskSize {
    /// Sums regular file sizes under `path`, skipping symlinks; unreadable entries count as zero.
    public static func directorySize(at path: String) -> UInt64 {
        let fm = FileManager.default
        var total: UInt64 = 0
        var stack = [path]
        while let dir = stack.popLast() {
            guard let names = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for name in names {
                let full = (dir as NSString).appendingPathComponent(name)
                guard let attrs = try? fm.attributesOfItem(atPath: full),
                      let type = attrs[.type] as? FileAttributeType else { continue }
                switch type {
                case .typeSymbolicLink: continue
                case .typeDirectory: stack.append(full)
                default:
                    let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
                    total = total.addingReportingOverflow(size).overflow ? .max : total + size
                }
            }
        }
        return total
    }

    /// Sums the sizes of all paths, measuring each one concurrently.
    public static func totalSize(of paths: [String]) -> UInt64 {
        let sizes = Locked([UInt64]())
        DispatchQueue.concurrentPerform(iterations: paths.count) { i in
            let size = directorySize(at: paths[i])
            sizes.mutate { $0.append(size) }
        }
        return sizes.value.reduce(0) { $0.addingReportingOverflow($1).overflow ? .max : $0 + $1 }
    }

    /// Whole KB, MB or GB values print without a decimal; others print one decimal.
    public static func format(_ bytes: UInt64) -> String {
        let units: [(UInt64, String)] = [(1 << 30, "GB"), (1 << 20, "MB"), (1 << 10, "KB")]
        for (unit, name) in units where bytes >= unit {
            let tenths = (Double(bytes) / Double(unit) * 10).rounded() / 10
            if tenths == tenths.rounded() { return "\(Int64(tenths)) \(name)" }
            return "\(tenths) \(name)"
        }
        return "\(bytes) B"
    }
}

private final class Locked<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: T
    init(_ value: T) { _value = value }
    var value: T { lock.withLock { _value } }
    func mutate(_ body: (inout T) -> Void) { lock.withLock { body(&_value) } }
}
