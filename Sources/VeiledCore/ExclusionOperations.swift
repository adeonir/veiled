import Darwin
import Foundation

/// Why an exclusion operation refused a folder or could not exclude it.
public enum ExclusionError: LocalizedError, Equatable {
    case noSuchDirectory(String)
    case notDirectory(String)
    case notManaged(String)
    case attribute(path: String, reason: String)

    public var errorDescription: String? {
        switch self {
        case .noSuchDirectory(let path): "\(path): no such directory"
        case .notDirectory(let path): "\(path): not a directory"
        case .notManaged(let path): "\(path): not managed by veiled"
        case .attribute(let path, let reason): "\(path): \(reason)"
        }
    }
}

/// The add, remove, and reset the app and the CLI share. A save that fails while adding or
/// removing one folder leaves its attribute and the config as they were.
extension CoreStore {
    /// An added folder, with the managed parent that already covered it.
    public struct Addition: Equatable, Sendable {
        public var path: String
        public var coveringPath: String?

        public var coveredMessage: String? {
            coveringPath.map { "\(path) is already covered by \($0)" }
        }
    }

    /// A removed folder. `attributeFailure` is set when the folder left the managed list
    /// but its attribute could not be cleared.
    public struct Removal: Equatable, Sendable {
        public var folderMissing: Bool
        public var attributeFailure: Reconfirmation.Failure?
    }

    /// The outcome of removing several exclusions; each failed folder stays managed.
    public struct Reset: Equatable, Sendable {
        public var removed: [String]
        public var failures: [Reconfirmation.Failure]
    }

    /// The canonical form of a folder that can be excluded.
    public func resolveExclusionFolder(_ path: String) throws -> String {
        guard let canonical = Self.canonicalPath(path) else { throw ExclusionError.noSuchDirectory(path) }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: canonical, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ExclusionError.notDirectory(canonical)
        }
        return canonical
    }

    public func addExclusion(_ path: String) throws -> Addition {
        var addition = Addition(path: try resolveExclusionFolder(path))
        let folder = addition.path
        var restore: (() -> Void)?
        try updateExclusions(onSaveFailure: { restore?() }) { config, registry in
            addition.coveringPath = registry.paths.first { folder != $0 && folder.hasPrefix($0 == "/" ? "/" : $0 + "/") }
            let previous = TimeMachine.attribute(of: folder)
            do {
                try TimeMachine.add(folder)
            } catch {
                throw ExclusionError.attribute(path: folder, reason: error.localizedDescription)
            }
            restore = { TimeMachine.restore(previous, at: folder) }
            if !config.extraExclusions.contains(folder) { config.extraExclusions.append(folder) }
            if !registry.paths.contains(folder) { registry.paths.append(folder) }
        }
        return addition
    }

    /// Removes a managed folder, named as the registry holds it.
    public func removeExclusion(_ path: String) throws -> Removal {
        var removal = Removal(folderMissing: Self.canonicalPath(path) == nil)
        var restore: (() -> Void)?
        try updateExclusions(onSaveFailure: { restore?() }) { config, registry in
            guard registry.paths.contains(path) else { throw ExclusionError.notManaged(path) }
            if !removal.folderMissing {
                let previous = TimeMachine.attribute(of: path)
                do {
                    try TimeMachine.remove(path)
                    restore = { TimeMachine.restore(previous, at: path) }
                } catch {
                    removal.attributeFailure = Reconfirmation.Failure(path: path, reason: error.localizedDescription)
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
        return removal
    }

    /// Returns the confirmed folders to the backup. A folder gone from disk counts as removed.
    public func removeExclusions(_ confirmed: [String]) throws -> Reset {
        let confirmed = Set(confirmed)
        var reset = Reset(removed: [], failures: [])
        try updateExclusions { config, registry in
            for path in registry.paths where confirmed.contains(path) {
                do {
                    try TimeMachine.remove(path)
                    reset.removed.append(path)
                } catch let error as POSIXError where error.code == .ENOENT || error.code == .ENOTDIR {
                    reset.removed.append(path)
                } catch {
                    reset.failures.append(Reconfirmation.Failure(path: path, reason: error.localizedDescription))
                }
            }
            let removed = Set(reset.removed)
            registry.paths.removeAll { removed.contains($0) }
            let remaining = Set(registry.paths)
            config.extraExclusions.removeAll { !remaining.contains($0) }
            registry.savedBytes = nil
            registry.savedBytesMeasuredAt = nil
        }
        return reset
    }

    /// Returns the target of a link that replaced a managed folder to the backup. A failure keeps
    /// the target listed, so the person can try again.
    public func includeLinkedTarget(_ target: String) throws {
        try updateRegistry { registry in
            guard registry.linkedTargets.contains(target) else { return }
            do {
                try TimeMachine.remove(target)
            } catch let error as POSIXError where error.code == .ENOENT || error.code == .ENOTDIR {
                // A target that is gone has nothing left to include.
            } catch {
                throw ExclusionError.attribute(path: target, reason: error.localizedDescription)
            }
            registry.linkedTargets.removeAll { $0 == target }
        }
    }

    /// The path with its links resolved, the form the registry holds; nil when nothing exists there.
    public static func canonicalPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
