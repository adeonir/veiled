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
        public var failures: [Reconfirmation.Failure]
        public var totalExclusions: Int
        public var savedBytes: UInt64?
        /// The measured size of each excluded, reapplied, and returned folder.
        public var folderBytes: [String: UInt64] = [:]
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
    /// A path in `skipping` is left untouched, and `progress` receives the number
    /// of changes processed so far.
    public static func apply(
        store: CoreStore, skipping: Set<String> = [], progress: ((Int) -> Void)? = nil,
        warn: ((String) -> Void)? = nil, report: ((String) -> Void)? = nil
    ) throws -> Applied {
        let config = try store.loadConfig()
        var applied = Applied(excluded: [], reapplied: [], returned: [], failures: [], totalExclusions: 0, savedBytes: nil)
        try store.updateRegistry { registry in
            let pathsBeforeScan = registry.paths
            let pruned = prune(&registry, report: report)
            var processed = 0
            let tick = { processed += 1; progress?(processed) }
            let outcome = Reconfirmation.run(registry: &registry, config: config, skipping: skipping, progress: tick)
            outcome.failures.forEach { warn?($0.message) }
            if let report { outcome.returned.forEach { report("returned to backup: \($0)") } }
            let candidates = unregistered(ArtifactScanner.scan(config: config, report: report), registry: registry)
            var failed = outcome.failures
            applied.excluded = exclude(
                candidates.filter { !skipping.contains($0) }, registry: &registry, progress: tick,
                warn: { message, failure in warn?(message); failed.append(failure) })
            recordLinkedTargets(of: pruned, registry: &registry, warn: warn)
            applied.reapplied = outcome.reapplied
            applied.returned = outcome.returned
            applied.failures = failed
            var measured: [String: UInt64] = [:]
            if registry.paths != pathsBeforeScan || registry.savedBytes == nil {
                measured = measureSavedBytes(&registry)
            }
            let changed = Set(applied.excluded + applied.reapplied + applied.returned)
            measured.merge(DiskSize.sizes(of: Array(changed.filter { measured[$0] == nil }))) { current, _ in current }
            applied.folderBytes = measured.filter { changed.contains($0.key) }
            applied.totalExclusions = registry.paths.count
            applied.savedBytes = registry.savedBytes
        }
        return applied
    }

    /// Completes a scan whose preview was empty: drops the stale entries, which the preview does
    /// not list, and changes no attribute. It does not search for folders again, so it never
    /// excludes one that the preview did not show.
    public static func finishWithoutChanges(store: CoreStore) throws -> Applied {
        var applied = Applied(excluded: [], reapplied: [], returned: [], failures: [], totalExclusions: 0, savedBytes: nil)
        try store.updateRegistry { registry in
            let pruned = prune(&registry, report: nil)
            recordLinkedTargets(of: pruned, registry: &registry, warn: nil)
            if !pruned.isEmpty { measureSavedBytes(&registry) }
            applied.totalExclusions = registry.paths.count
            applied.savedBytes = registry.savedBytes
        }
        return applied
    }

    @discardableResult
    private static func measureSavedBytes(_ registry: inout Registry) -> [String: UInt64] {
        let measured = DiskSize.sizes(of: registry.paths)
        let bytes = DiskSize.sum(of: registry.paths, in: measured)
        registry.savedBytes = bytes > 0 ? bytes : nil
        registry.savedBytesMeasuredAt = bytes > 0 ? Int64(Date.now.timeIntervalSince1970) : nil
        return measured
    }

    /// Excludes each path from Time Machine and registers the ones that succeed,
    /// returning the successfully excluded paths in the order received.
    private static func exclude(
        _ paths: [String], registry: inout Registry, progress: () -> Void,
        warn: (String, Reconfirmation.Failure) -> Void
    ) -> [String] {
        var excluded: [String] = []
        for path in paths {
            defer { progress() }
            do {
                if !TimeMachine.isExcluded(path) { try TimeMachine.add(path) }
                registry.paths.append(path)
                excluded.append(path)
            } catch {
                let failure = Reconfirmation.Failure(path: path, reason: error.localizedDescription)
                warn(failure.message, failure)
            }
        }
        return excluded
    }

    /// Drops the entries that are no longer directories and returns them.
    @discardableResult
    private static func prune(_ registry: inout Registry, report: ((String) -> Void)?) -> [String] {
        var pruned: [String] = []
        registry.paths.removeAll { path in
            let exists = ArtifactScanner.isRealDirectory(path)
            if !exists {
                report?("pruning stale entry: \(path)")
                pruned.append(path)
            }
            return !exists
        }
        return pruned
    }

    /// A link that replaced a registered folder can point at a folder an earlier scan excluded
    /// through it. The registry keeps the target until the person includes it again, and the
    /// warning names it. The attribute stays, because its value does not show who set it.
    private static func recordLinkedTargets(
        of pruned: [String], registry: inout Registry, warn: ((String) -> Void)?
    ) {
        registry.linkedTargets = registry.pendingLinkedTargets
        let registered = Set(registry.paths)
        for entry in pruned {
            let link = ArtifactScanner.withoutTrailingSlashes(entry)
            guard (try? FileManager.default.destinationOfSymbolicLink(atPath: link)) != nil,
                let resolved = realpath(link, nil)
            else { continue }
            defer { free(resolved) }
            let target = String(cString: resolved)
            let exclusion = TimeMachine.exclusion(of: target)
            guard !registered.contains(target), ArtifactScanner.isRealDirectory(target), exclusion != .included
            else { continue }
            if !registry.linkedTargets.contains(target) { registry.linkedTargets.append(target) }
            let state = exclusion == .excluded ? "is still" : "may still be"
            warn?(
                "\(link) is now a link; its target \(target) \(state) excluded from the backup and "
                    + "veiled no longer manages it - to include it again, run: tmutil removeexclusion \"\(target)\"")
        }
    }

    private static func unregistered(_ candidates: [String], registry: Registry) -> [String] {
        let registered = Set(registry.paths)
        return candidates.filter { !registered.contains($0) }
    }
}
