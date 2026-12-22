import Foundation

public enum Reconfirmation {
    public struct Outcome: Equatable, Sendable {
        public var returned: [String] = []
        public var reapplied: [String] = []
        /// One entry per attribute change that failed; the entry stays registered.
        public var failures: [Failure] = []
    }

    public struct Failure: Equatable, Sendable {
        public var path: String
        public var reason: String

        public init(path: String, reason: String) {
            self.path = path
            self.reason = reason
        }

        public var message: String { "\(path): \(reason)" }
    }

    /// Returns unconfirmed entries to the backup, then re-applies the attribute to registered folders
    /// that lost it. `home` is the folder whose `.gitignore` is not applied; a path in `skipping` is
    /// left as it is, and `progress` is called once per change processed.
    public static func run(
        registry: inout Registry, config: Config, home: String = NSHomeDirectory(),
        skipping: Set<String> = [], progress: (() -> Void)? = nil
    ) -> Outcome {
        var outcome = Outcome()
        for path in unconfirmed(registry.paths, config: config, home: home) where !skipping.contains(path) {
            defer { progress?() }
            do {
                try TimeMachine.remove(path)
                registry.paths.removeAll { $0 == path }
                outcome.returned.append(path)
            } catch {
                outcome.failures.append(Failure(path: path, reason: error.localizedDescription))
            }
        }
        let lost = lostExclusions(registry.paths).filter { !skipping.contains($0) }
        for (path, result) in zip(lost, TimeMachine.add(lost)) {
            switch result {
            case .success: outcome.reapplied.append(path)
            case .failure(let error): outcome.failures.append(Failure(path: path, reason: error.localizedDescription))
            }
            progress?()
        }
        return outcome
    }

    public static func preview(registry: Registry, config: Config, home: String = NSHomeDirectory()) -> Outcome {
        var outcome = Outcome()
        outcome.returned = unconfirmed(registry.paths, config: config, home: home)
        let returning = Set(outcome.returned)
        outcome.reapplied = lostExclusions(registry.paths.filter { !returning.contains($0) })
        return outcome
    }

    private static func lostExclusions(_ paths: [String]) -> [String] {
        paths.filter { !TimeMachine.isExcluded($0) }
    }

    static func unconfirmed(_ paths: [String], config: Config, home: String) -> [String] {
        let extra = Set(config.extraExclusions)
        let ignorePaths = Set(config.ignorePaths)
        var ignoredByRepository: [String: Set<String>?] = [:]
        func ignoredByGit(_ repository: String) -> Set<String>? {
            if let cached = ignoredByRepository[repository] { return cached }
            let ignored = (try? GitScanner.ignoredDirectories(in: repository)).map(Set.init)
            ignoredByRepository[repository] = .some(ignored)
            return ignored
        }
        func holdsFolderKeptByIgnorePaths(_ path: String, repository: String?) -> Bool {
            guard let repository, ignorePaths.contains(where: { $0.hasPrefix(path + "/") }),
                !ArtifactScanner.matchesByName(path, rules: config.rules),
                let ignored = ignoredByGit(repository)
            else { return false }
            return ArtifactScanner.holdsKeptFolder(path, ignorePaths: ignorePaths, ignoredByGit: ignored)
        }
        func lacksAnyConfirmation(_ path: String, repository: String?) -> Bool {
            guard lacksSibling(path, rules: config.rules) else { return false }
            guard let repository else { return true }
            guard let ignored = ignoredByGit(repository) else { return false }
            return !ignored.contains { path == $0 || path.hasPrefix($0 + "/") }
        }
        return paths.filter { path in
            guard !extra.contains(path) else { return false }
            if ArtifactScanner.isIgnored(path, ignorePaths: ignorePaths, searchPaths: config.searchPaths) {
                return true
            }
            let repository = nearestRepository(above: path).flatMap {
                GitScanner.appliesGitignore(ofRepository: $0, home: home) ? $0 : nil
            }
            return holdsFolderKeptByIgnorePaths(path, repository: repository)
                || lacksAnyConfirmation(path, repository: repository)
        }
    }

    private static func nearestRepository(above path: String) -> String? {
        var directory = (path as NSString).deletingLastPathComponent
        while true {
            if GitScanner.isRepository(directory) { return directory }
            let parent = (directory as NSString).deletingLastPathComponent
            if parent == directory { return nil }
            directory = parent
        }
    }

    private static func lacksSibling(_ path: String, rules: [Rule]) -> Bool {
        let name = (path as NSString).lastPathComponent
        let parent = (path as NSString).deletingLastPathComponent
        let siblings: [String]
        switch Builtins.siblings(for: name, rules: rules) {
        case let listed? where !listed.isEmpty: siblings = listed
        case nil where name == "tmp" || name == ".tmp": siblings = []
        default: return false
        }
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: parent) else { return false }
        return !siblings.contains { pattern in names.contains { ArtifactScanner.matches(pattern, $0) } }
    }
}
