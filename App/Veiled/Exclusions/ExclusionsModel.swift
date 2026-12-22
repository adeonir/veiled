import Foundation
import Observation
import VeiledCore

enum ExclusionFailure: Equatable {
    case add(String)
    case remove(String)
}

struct ExclusionEntry: Identifiable, Equatable {
    let path: String

    var id: String { path }

    var name: String {
        (path as NSString).lastPathComponent
    }
}

@MainActor
@Observable
final class ExclusionsModel {
    private(set) var entries: [ExclusionEntry] = []
    private(set) var savedBytes: UInt64?
    private(set) var measuredAt: Date?
    private(set) var alertText: String?
    private(set) var failure: ExclusionFailure?
    private(set) var sizes: [String: UInt64] = [:]
    var query = ""
    var selection: String?
    private let store: CoreStore

    init(store: CoreStore = CoreStore(directory: CoreStore.dataDirectory())) {
        self.store = store
    }

    var filtered: [ExclusionEntry] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return entries }
        return entries.filter {
            $0.name.localizedCaseInsensitiveContains(text) || $0.path.localizedCaseInsensitiveContains(text)
        }
    }

    var countLabel: String {
        let total = entries.count
        if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            return "\(filtered.count) of \(total) folders"
        }
        return "\(total) \(total == 1 ? "folder" : "folders") excluded"
    }

    var failureFolder: String? {
        switch failure {
        case .add(let path), .remove(let path): (path as NSString).lastPathComponent
        case nil: nil
        }
    }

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

    func removeSelected() async {
        guard let path = selection else { return }
        selection = nil
        await remove(path)
    }

    func dismissFailure() {
        failure = nil
    }

    func add(_ path: String) async {
        let canonical: String
        do {
            canonical = try store.resolveExclusionFolder(path)
        } catch {
            alertText = error.localizedDescription
            return
        }
        let addition = await Task.detached(priority: .utility) { [store] in
            try? store.addExclusion(canonical)
        }.value
        failure = addition == nil ? .add(canonical) : nil
        if let message = addition?.coveredMessage {
            alertText = [alertText, message].compactMap { $0 }.joined(separator: "\n")
        }
        await load()
    }

    func addDropped(_ paths: [String]) async {
        for path in paths where Self.isDirectory(path) {
            await add(path)
        }
    }

    func remove(_ path: String) async {
        let (warning, failed) = await Task.detached(priority: .utility) { [store] () -> (String?, Bool) in
            do {
                return (try store.removeExclusion(path).attributeFailure?.message, false)
            } catch ExclusionError.notManaged {
                return (nil, false)
            } catch {
                return (nil, true)
            }
        }.value
        alertText = warning
        failure = failed ? .remove(path) : nil
        await load()
    }

    func retryFailure() async {
        switch failure {
        case .add(let path): await add(path)
        case .remove(let path): await remove(path)
        case nil: break
        }
    }

    func removeAll() async {
        let paths = entries.map(\.path)
        let message = await Task.detached(priority: .utility) { [store] () -> String? in
            do {
                let failures = try store.removeExclusions(paths).failures
                return failures.isEmpty ? nil : failures.map(\.message).joined(separator: "\n")
            } catch {
                return error.localizedDescription
            }
        }.value
        if let message {
            alertText = message
        }
        await load()
    }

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

    func dismissAlert() {
        alertText = nil
    }

    nonisolated private static func isDirectory(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
