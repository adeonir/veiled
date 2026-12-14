import Foundation

/// Runs the scan against a store: the preview computes what would change without
/// writing anything, and the apply writes the attributes and the registry under
/// the store's exclusive lock.
public enum ScanRunner {
    /// What a scan would change: the exclusions it would add, the registered
    /// folders that lost the attribute, and the entries that would return to the
    /// backup.
    public struct Preview: Equatable, Sendable {
        public var newExclusions: [String]
        public var reapplied: [String]
        public var returned: [String]

        public init(newExclusions: [String], reapplied: [String], returned: [String]) {
            self.newExclusions = newExclusions
            self.reapplied = reapplied
            self.returned = returned
        }

        public var isEmpty: Bool {
            newExclusions.isEmpty && reapplied.isEmpty && returned.isEmpty
        }
    }

    /// What an applied scan actually did, with one message per path that failed;
    /// a failed path keeps its registry entry where one exists.
    public struct Applied: Equatable, Sendable {
        public var excluded: [String]
        public var reapplied: [String]
        public var returned: [String]
        public var failures: [String]
        public var totalExclusions: Int
        public var savedBytes: UInt64?
    }

    /// Computes the preview: the config migration would produce and the registry as
    /// it stands, with stale entries dropped from the copy, and nothing written.
    public static func preview(
        store: CoreStore, report: ((String) -> Void)? = nil
    ) throws -> Preview {
        let config = try store.previewScanConfig()
        var registry = try store.previewRegistry()
        prune(&registry, report: report)
        let outcome = Reconfirmation.preview(registry: registry, config: config)
        let returning = Set(outcome.returned)
        registry.paths.removeAll { returning.contains($0) }
        let candidates = unregistered(ArtifactScanner.scan(config: config, report: report), registry: registry)
        return Preview(newExclusions: candidates, reapplied: outcome.reapplied, returned: outcome.returned)
    }

    /// Applies the scan: prunes stale entries, returns the unconfirmed ones to the
    /// backup, re-applies the lost attributes, excludes the new paths, and refreshes
    /// the saved bytes, all under the store's exclusive lock. A failure to change
    /// one path is reported through `warn` and leaves the other paths registered.
    public static func apply(
        store: CoreStore, warn: ((String) -> Void)? = nil, report: ((String) -> Void)? = nil
    ) throws -> Applied {
        let config = try store.loadConfig()
        var applied = Applied(excluded: [], reapplied: [], returned: [], failures: [], totalExclusions: 0, savedBytes: nil)
        try store.updateRegistry { registry in
            let pathsBeforeScan = registry.paths
            prune(&registry, report: report)
            let outcome = Reconfirmation.run(registry: &registry, config: config)
            outcome.failures.forEach { warn?($0) }
            if let report { outcome.returned.forEach { report("returned to backup: \($0)") } }
            let candidates = unregistered(ArtifactScanner.scan(config: config, report: report), registry: registry)
            applied.excluded = exclude(candidates, registry: &registry, warn: warn)
            applied.reapplied = outcome.reapplied
            applied.returned = outcome.returned
            applied.failures = outcome.failures
            if registry.paths != pathsBeforeScan || registry.savedBytes == nil {
                let bytes = DiskSize.totalSize(of: registry.paths)
                registry.savedBytes = bytes > 0 ? bytes : nil
                registry.savedBytesMeasuredAt = bytes > 0 ? Int64(Date.now.timeIntervalSince1970) : nil
            }
            applied.totalExclusions = registry.paths.count
            applied.savedBytes = registry.savedBytes
        }
        return applied
    }

    /// Excludes each path from Time Machine and registers the ones that succeed,
    /// returning the successfully excluded paths in the order received.
    private static func exclude(
        _ paths: [String], registry: inout Registry, warn: ((String) -> Void)?
    ) -> [String] {
        var excluded: [String] = []
        for path in paths {
            do {
                if !TimeMachine.isExcluded(path) { try TimeMachine.add(path) }
                registry.paths.append(path)
                excluded.append(path)
            } catch {
                warn?("\(path): \(error.localizedDescription)")
            }
        }
        return excluded
    }

    private static func prune(_ registry: inout Registry, report: ((String) -> Void)?) {
        registry.paths.removeAll { path in
            var directory: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: path, isDirectory: &directory) && directory.boolValue
            if !exists { report?("pruning stale entry: \(path)") }
            return !exists
        }
    }

    private static func unregistered(_ candidates: [String], registry: Registry) -> [String] {
        let registered = Set(registry.paths)
        return candidates.filter { !registered.contains($0) }
    }
}
