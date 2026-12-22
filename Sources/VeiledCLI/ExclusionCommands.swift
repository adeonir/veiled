import Darwin
import Foundation
import VeiledCore

struct ExclusionCommands {
    private let store = CoreStore(directory: CoreStore.dataDirectory())
    private let fileManager = FileManager.default

    func add(_ argument: String) throws {
        let expanded = expandTilde(argument)
        guard let path = canonicalPath(expanded) else {
            throw ExclusionError(path: expanded, reason: "no such directory")
        }
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ExclusionError(path: path, reason: "not a directory")
        }

        try store.updateExclusions { config, registry in
            if let ancestor = registry.paths.first(where: { path.hasPrefix($0 == "/" ? "/" : $0 + "/") && path != $0 }) {
                warn("\(path) is already covered by \(ancestor)")
            }
            do {
                try TimeMachine.add(path)
            } catch {
                throw ExclusionError(path: path, reason: error.localizedDescription)
            }
            if !config.extraExclusions.contains(path) { config.extraExclusions.append(path) }
            if !registry.paths.contains(path) { registry.paths.append(path) }
        }
        print("Added: \(path)")
    }

    func remove(_ argument: String, verbose: Bool) throws {
        let expanded = expandTilde(argument)
        let canonical = canonicalPath(expanded)
        let path = canonical ?? absolutePath(expanded)

        try store.updateExclusions { config, registry in
            guard registry.paths.contains(path) else {
                throw ExclusionError(path: path, reason: "not managed by veiled")
            }
            if canonical != nil {
                do {
                    try TimeMachine.remove(path)
                } catch {
                    warn("\(path): \(error.localizedDescription)")
                }
            } else if verbose {
                FileHandle.standardError.write(Data("verbose: \(path) no longer exists on disk, skipping attribute removal\n".utf8))
            }
            config.extraExclusions.removeAll { $0 == path }
            registry.paths.removeAll { $0 == path }
            let size = DiskSize.bytesFreed(byRemoving: path, keeping: registry.paths)
            if size > 0 {
                let saved = registry.savedBytes ?? 0
                registry.savedBytes = saved - min(saved, size)
            }
        }
        print("Removed: \(path)")
    }

    func reset(yes: Bool) throws {
        try store.validateConfig()
        let snapshot = try store.loadRegistry().paths
        guard !snapshot.isEmpty else {
            print("No exclusions to remove.")
            return
        }
        if !yes {
            let prompt = "Remove \(exclusionCount(snapshot.count))? [y/N] "
            FileHandle.standardOutput.write(Data(prompt.utf8))
            guard readLine()?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "y" else {
                print("Aborted.")
                return
            }
        }

        let confirmed = Set(snapshot)
        var removed: Set<String> = []
        var failureCount = 0
        try store.updateExclusions { config, registry in
            for path in registry.paths where confirmed.contains(path) {
                do {
                    try TimeMachine.remove(path)
                    removed.insert(path)
                } catch let error as POSIXError where error.code == .ENOENT || error.code == .ENOTDIR {
                    removed.insert(path)
                } catch {
                    warn("\(path): \(error.localizedDescription)")
                    failureCount += 1
                }
            }
            registry.paths.removeAll { removed.contains($0) }
            let remaining = Set(registry.paths)
            config.extraExclusions.removeAll { !remaining.contains($0) }
            registry.savedBytes = nil
        }
        let failures = failureCount == 0 ? "" : ", \(failureCount) failed"
        print("Removed: \(exclusionCount(removed.count))\(failures)")
    }

    private func exclusionCount(_ count: Int) -> String {
        "\(count) \(count == 1 ? "exclusion" : "exclusions")"
    }

    private func absolutePath(_ path: String) -> String {
        let absolute = path.hasPrefix("/") ? path : fileManager.currentDirectoryPath + "/" + path
        var components: [Substring] = []
        for component in absolute.split(separator: "/") {
            switch component {
            case ".": continue
            case "..": _ = components.popLast()
            default: components.append(component)
            }
        }
        return "/" + components.joined(separator: "/")
    }

    private func expandTilde(_ path: String) -> String {
        let home = NSHomeDirectory()
        if path == "~" { return home }
        if path.hasPrefix("~/") { return home + path.dropFirst() }
        return path
    }

    private func canonicalPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    private func warn(_ message: String) {
        FileHandle.standardError.write(Data("warning: \(message)\n".utf8))
    }
}

private struct ExclusionError: LocalizedError {
    let path: String
    let reason: String

    var errorDescription: String? { "\(path): \(reason)" }
}
