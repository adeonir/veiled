import Foundation
import Observation
import VeiledCore

/// The exclusion change whose failure the pane reports, kept so Try Again
/// repeats the same change.
enum ExclusionFailure: Equatable {
    case add(String)
    case remove(String)
}

/// One managed exclusion: the folder's path with the name shown in the list.
struct ExclusionEntry: Identifiable, Equatable {
    let path: String

    var id: String { path }

    var name: String {
        (path as NSString).lastPathComponent
    }
}

/// The exclusions pane's state: the managed folders, the search query, and the
/// saved-space measurement. Every operation applies through the package's store,
/// off the main thread, and reports the result back to the interface.
@MainActor
@Observable
final class ExclusionsModel {
    private(set) var entries: [ExclusionEntry] = []
    private(set) var savedBytes: UInt64?
    private(set) var measuredAt: Date?
    private(set) var alertText: String?
    /// The failed add or remove the pane reports, cleared by a successful change.
    private(set) var failure: ExclusionFailure?
    /// The measured saved space of each managed folder, by path.
    private(set) var sizes: [String: UInt64] = [:]
    var query = ""
    /// The row selected in the table, the target of the `−` control.
    var selection: String?
    private let store: CoreStore

    init(store: CoreStore = CoreStore(directory: CoreStore.dataDirectory())) {
        self.store = store
    }

    /// The exclusions matching the query by name or path, case-insensitive.
    var filtered: [ExclusionEntry] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return entries }
        return entries.filter {
            $0.name.localizedCaseInsensitiveContains(text) || $0.path.localizedCaseInsensitiveContains(text)
        }
    }

    /// The footer's folder count: all folders, or the matches of the search out of all.
    var countLabel: String {
        let total = entries.count
        if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            return "\(filtered.count) of \(total) folders"
        }
        return "\(total) \(total == 1 ? "folder" : "folders") excluded"
    }

    /// The name of the folder whose update failed, for the failure card's headline.
    var failureFolder: String? {
        switch failure {
        case .add(let path), .remove(let path): (path as NSString).lastPathComponent
        case nil: nil
        }
    }

    /// Loads the managed exclusions and the cached measurement without writing
    /// anything, then measures the folders that have no size yet.
    func load() async {
        let registry = await Task.detached(priority: .utility) { [store] in
            try? store.previewRegistry()
        }.value ?? Registry()
        apply(registry)
        let missing = registry.paths.filter { sizes[$0] == nil }
        guard !missing.isEmpty else { return }
        let measured = await Task.detached(priority: .utility) {
            missing.map { ($0, DiskSize.directorySize(at: $0)) }
        }.value
        for (path, size) in measured where entries.contains(where: { $0.path == path }) {
            sizes[path] = size
        }
    }

    /// Removes the selected exclusion.
    func removeSelected() async {
        guard let path = selection else { return }
        selection = nil
        await remove(path)
    }

    /// Closes the failure card, leaving the exclusion unchanged.
    func dismissFailure() {
        failure = nil
    }

    /// Excludes a folder: applies the attribute, then registers it in the config
    /// and the registry. A path already covered by a registered ancestor still
    /// registers, the way the CLI's add does.
    func add(_ path: String) async {
        guard let canonical = Self.canonicalPath(path) else {
            alertText = "\(path): no such directory"
            return
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: canonical, isDirectory: &isDirectory), isDirectory.boolValue else {
            alertText = "\(canonical): not a directory"
            return
        }
        let wasExcluded = TimeMachine.isExcluded(canonical)
        let failed = await Task.detached(priority: .utility) { [store] in
            do {
                try store.updateExclusions { config, registry in
                    try TimeMachine.add(canonical)
                    if !config.extraExclusions.contains(canonical) { config.extraExclusions.append(canonical) }
                    if !registry.paths.contains(canonical) { registry.paths.append(canonical) }
                }
                return false
            } catch {
                if !wasExcluded, TimeMachine.isExcluded(canonical) {
                    try? TimeMachine.remove(canonical)
                }
                return true
            }
        }.value
        failure = failed ? .add(canonical) : nil
        await load()
    }

    /// Adds the folders dropped from Finder, skipping anything that is not a directory.
    func addDropped(_ paths: [String]) async {
        for path in paths where Self.isDirectory(path) {
            await add(path)
        }
    }

    /// Removes one exclusion: clears the attribute and unregisters it. A folder
    /// already gone from disk unregisters without an attribute removal, and a
    /// failed removal warns while the path still unregisters, the way the CLI's
    /// remove does.
    func remove(_ path: String) async {
        let wasExcluded = TimeMachine.isExcluded(path)
        let (warning, failed) = await Task.detached(priority: .utility) { [store] in
            do {
                var warning: String?
                try store.updateExclusions { config, registry in
                    guard registry.paths.contains(path) else { return }
                    if Self.canonicalPath(path) != nil {
                        do {
                            try TimeMachine.remove(path)
                        } catch {
                            warning = "\(path): \(error.localizedDescription)"
                        }
                    }
                    config.extraExclusions.removeAll { $0 == path }
                    registry.paths.removeAll { $0 == path }
                    let size = DiskSize.bytesFreed(byRemoving: path, keeping: registry.paths)
                    if size > 0 {
                        let saved = registry.savedBytes ?? 0
                        registry.savedBytes = saved - min(saved, size)
                    }
                }
                return (warning, false)
            } catch {
                if wasExcluded, !TimeMachine.isExcluded(path) {
                    try? TimeMachine.add(path)
                }
                return (nil, true)
            }
        }.value
        alertText = warning
        failure = failed ? .remove(path) : nil
        await load()
    }

    /// Repeats the failed add or remove the pane reports.
    func retryFailure() async {
        switch failure {
        case .add(let path): await add(path)
        case .remove(let path): await remove(path)
        case nil: break
        }
    }

    /// Removes every exclusion: clears each attribute and empties the registry.
    /// A folder that is gone from disk counts as removed.
    func removeAll() async {
        let failure = await Task.detached(priority: .utility) { [store] in
            do {
                try store.updateExclusions { config, registry in
                    var removed: Set<String> = []
                    for path in registry.paths {
                        do {
                            try TimeMachine.remove(path)
                            removed.insert(path)
                        } catch let error as POSIXError where error.code == .ENOENT || error.code == .ENOTDIR {
                            removed.insert(path)
                        } catch {
                            continue
                        }
                    }
                    registry.paths.removeAll { removed.contains($0) }
                    let remaining = Set(registry.paths)
                    config.extraExclusions.removeAll { !remaining.contains($0) }
                    registry.savedBytes = nil
                    registry.savedBytesMeasuredAt = nil
                }
                return nil as String?
            } catch {
                return error.localizedDescription
            }
        }.value
        if let failure {
            alertText = failure
        }
        await load()
    }

    /// Recomputes the saved space of every managed folder off the main thread and
    /// records the measurement in the registry. The sizes are computed under the
    /// registry's lock, the way the CLI's refresh does, so a concurrent change is
    /// never overwritten.
    func recalculate() async {
        let failure = await Task.detached(priority: .utility) { [store] in
            do {
                try store.updateRegistry {
                    guard !$0.paths.isEmpty else { return }
                    let bytes = DiskSize.totalSize(of: $0.paths)
                    $0.savedBytes = bytes > 0 ? bytes : nil
                    $0.savedBytesMeasuredAt = bytes > 0 ? Int64(Date.now.timeIntervalSince1970) : nil
                }
                return nil as String?
            } catch {
                return error.localizedDescription
            }
        }.value
        if let failure {
            alertText = failure
        }
        sizes = [:]
        await load()
    }

    private func apply(_ registry: Registry) {
        entries = registry.paths.map(ExclusionEntry.init)
        sizes = sizes.filter { size in registry.paths.contains(size.key) }
        if let selection, !registry.paths.contains(selection) { self.selection = nil }
        savedBytes = registry.savedBytes
        measuredAt = registry.savedBytesMeasuredAt.map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }

    /// Closes the failure alert.
    func dismissAlert() {
        alertText = nil
    }

    nonisolated private static func canonicalPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    nonisolated private static func isDirectory(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
