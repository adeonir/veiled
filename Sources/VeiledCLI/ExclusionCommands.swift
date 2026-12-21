import Darwin
import Foundation
import VeiledCore

struct ExclusionCommands {
    private let store = CoreStore(directory: CoreStore.dataDirectory())
    private let fileManager = FileManager.default

    func add(_ argument: String) throws {
        let addition = try store.addExclusion(expandTilde(argument))
        if let message = addition.coveredMessage { warn(message) }
        print("Added: \(addition.path)")
    }

    func remove(_ argument: String, verbose: Bool) throws {
        let expanded = expandTilde(argument)
        let path = canonicalPath(expanded) ?? absolutePath(expanded)
        let removal = try store.removeExclusion(path)
        if let failure = removal.attributeFailure {
            warn(failure.message)
        } else if removal.folderMissing && verbose {
            FileHandle.standardError.write(Data("verbose: \(path) no longer exists on disk, skipping attribute removal\n".utf8))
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

        let reset = try store.removeExclusions(snapshot)
        for failure in reset.failures { warn(failure.message) }
        let failures = reset.failures.isEmpty ? "" : ", \(reset.failures.count) failed"
        print("Removed: \(exclusionCount(reset.removed.count))\(failures)")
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
