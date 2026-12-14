import Foundation
import VeiledCore

enum RunScan {
    static func execute(dryRun: Bool) throws {
        let store = CoreStore(directory: CoreStore.dataDirectory())
        if dryRun {
            try preview(store)
        } else {
            try apply(store)
        }
    }

    private static func apply(_ store: CoreStore) throws {
        let config = try store.loadConfig()
        var summary = ""
        try store.updateRegistry { registry in
            let pathsBeforeScan = registry.paths
            prune(&registry)
            let outcome = Reconfirmation.run(registry: &registry, config: config)
            outcome.failures.forEach(warn)
            let candidates = unregistered(ArtifactScanner.scan(config: config), registry: registry)
            let added = exclude(candidates, registry: &registry)

            if registry.paths != pathsBeforeScan || registry.savedBytes == nil {
                let bytes = DiskSize.totalSize(of: registry.paths)
                registry.savedBytes = bytes > 0 ? bytes : nil
            }
            summary = scanSummary(outcome, added: added, registry: registry)
        }
        print(summary)
    }

    private static func exclude(_ paths: [String], registry: inout Registry) -> Int {
        var added = 0
        for path in paths {
            do {
                if !TimeMachine.isExcluded(path) { try TimeMachine.add(path) }
                registry.paths.append(path)
                added += 1
            } catch {
                warn("\(path): \(error.localizedDescription)")
            }
        }
        return added
    }

    private static func scanSummary(_ outcome: Reconfirmation.Outcome, added: Int, registry: Registry) -> String {
        var lines: [String] = []
        let returned = outcome.returned.count
        let reapplied = outcome.reapplied.count
        let saved = DiskSize.format(registry.savedBytes ?? 0)
        if returned > 0 {
            lines.append("Returned to backup: \(returned) exclusion\(returned == 1 ? "" : "s")")
        }
        if reapplied > 0 {
            lines.append("Re-applied: \(reapplied) lost exclusion\(reapplied == 1 ? "" : "s")")
        }
        if added > 0 {
            lines.append("Excluded: \(added) new path\(added == 1 ? "" : "s") (\(registry.paths.count) total, \(saved) saved)")
        } else {
            if reapplied == 0 { lines.append("Nothing new to exclude.") }
            lines.append("Managed: \(registry.paths.count) total, \(saved) saved")
        }
        return lines.joined(separator: "\n")
    }

    private static func warn(_ message: String) {
        FileHandle.standardError.write(Data("warning: \(message)\n".utf8))
    }

    private static func preview(_ store: CoreStore) throws {
        let config = try store.previewScanConfig()
        var registry = try store.previewRegistry()
        prune(&registry)
        let outcome = Reconfirmation.preview(registry: registry, config: config)
        let returning = Set(outcome.returned)
        registry.paths.removeAll { returning.contains($0) }
        let paths = unregistered(ArtifactScanner.scan(config: config), registry: registry)
        if paths.isEmpty, outcome.reapplied.isEmpty, outcome.returned.isEmpty {
            print("Nothing would change.")
        }
        printGroup("Would exclude:", paths)
        printGroup("Would re-apply:", outcome.reapplied)
        printGroup("Would return to backup:", outcome.returned)
    }

    private static func prune(_ registry: inout Registry) {
        registry.paths.removeAll { path in
            var directory: ObjCBool = false
            return !FileManager.default.fileExists(atPath: path, isDirectory: &directory) || !directory.boolValue
        }
    }

    private static func unregistered(_ candidates: [String], registry: Registry) -> [String] {
        let registered = Set(registry.paths)
        return candidates.filter { !registered.contains($0) }
    }

    private static func printGroup(_ heading: String, _ paths: [String]) {
        guard !paths.isEmpty else { return }
        print(heading)
        for path in paths { print("  \(path)") }
    }
}
