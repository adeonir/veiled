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
        sum(of: paths, in: sizes(of: paths))
    }

    /// Measures each distinct path concurrently, keyed by path.
    public static func sizes(of paths: [String]) -> [String: UInt64] {
        let distinct = Array(Set(paths))
        let sizes = Locked([String: UInt64]())
        DispatchQueue.concurrentPerform(iterations: distinct.count) { i in
            let size = directorySize(at: distinct[i])
            sizes.mutate { $0[distinct[i]] = size }
        }
        return sizes.value
    }

    /// Sums the measured size of each path, once per occurrence in `paths`.
    public static func sum(of paths: [String], in sizes: [String: UInt64]) -> UInt64 {
        paths.reduce(0) { total, path in
            let size = sizes[path] ?? 0
            return total.addingReportingOverflow(size).overflow ? .max : total + size
        }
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
