import Foundation

public enum ArtifactScanner {
    /// The deduplicated, sorted union of the repository results, the name search results, and the
    /// extra exclusions that are existing directories, not links. `home` is the folder the home
    /// protections apply to, and `backupDisks` are never searched.
    public static func scan(
        config: Config, home: String = NSHomeDirectory(), backupDisks: BackupDisks = .mounted(),
        report: ((String) -> Void)? = nil
    ) -> [String] {
        let traversal = traverse(
            searchPaths: config.searchPaths, ignorePaths: config.ignorePaths, rules: config.rules, home: home,
            backupDisks: backupDisks, report: report)
        var paths = Set(traversal)
        for extra in config.extraExclusions where isRealDirectory(extra) { paths.insert(extra) }
        if paths.isEmpty { report?("scan found no paths to evaluate") }
        return paths.sorted()
    }

    static func traverse(
        searchPaths: [String], ignorePaths: [String], rules: [Rule], home: String,
        backupDisks: BackupDisks, report: ((String) -> Void)? = nil
    ) -> [String] {
        let ignored = Set(ignorePaths)
        var results: [String] = []
        var repositories: [String] = []
        var refused: [(path: String, siblings: [String])] = []
        var stack = searchPaths
        let manager = FileManager.default

        while let directory = stack.popLast() {
            guard isDirectory(directory) else {
                report?("skipping non-existent path: \(directory)")
                continue
            }
            guard !ignored.contains(directory) else { continue }
            guard !backupDisks.contains(directory) else {
                report?("skipping Time Machine backup disk: \(directory)")
                continue
            }
            if GitScanner.appliesGitignore(ofRepository: directory, home: home), GitScanner.isRepository(directory) {
                repositories.append(directory)
            }
            guard let names = try? manager.contentsOfDirectory(atPath: directory) else {
                report?("cannot read directory: \(directory)")
                continue
            }

            for name in names {
                let path = (directory as NSString).appendingPathComponent(name)
                guard isRealDirectory(path) else { continue }
                if directory == home, isUnlistedHidden(path, searchPaths: searchPaths) { continue }
                guard let siblings = Builtins.siblings(for: name, rules: rules) else {
                    stack.append(path)
                    continue
                }
                if siblings.isEmpty || siblings.contains(where: { pattern in names.contains { matches(pattern, $0) } }) {
                    results.append(path)
                } else {
                    refused.append((path, siblings))
                    stack.append(path)
                }
            }
        }

        let listedByGit = GitScanner.scan(repositories: repositories, report: report)
        let listed = Set(listedByGit)
        let ignoredByGit = listedByGit.filter { !holdsKeptFolder($0, ignorePaths: ignored, ignoredByGit: listed) }
        results += ignoredByGit
        func isExcludedByGit(_ path: String) -> Bool {
            ignoredByGit.contains { path == $0 || path.hasPrefix($0 + "/") }
        }
        func removeResults(inside folder: String) {
            results.removeAll { $0.hasPrefix(folder + "/") }
        }
        let excludedByGit = refused.filter { isExcludedByGit($0.path) }
        let unconfirmed = refused.filter { !isExcludedByGit($0.path) }
        for folder in excludedByGit { removeResults(inside: folder.path) }
        for folder in unconfirmed {
            report?("refused \(folder.path): expected a sibling named \(folder.siblings.joined(separator: ", "))")
        }
        return results.filter { !isIgnored($0, ignorePaths: ignored, searchPaths: searchPaths) }
    }

    static func matchesByName(_ path: String, rules: [Rule]) -> Bool {
        let name = (path as NSString).lastPathComponent
        guard let siblings = Builtins.siblings(for: name, rules: rules) else { return false }
        if siblings.isEmpty { return true }
        let parent = (path as NSString).deletingLastPathComponent
        let names = (try? FileManager.default.contentsOfDirectory(atPath: parent)) ?? []
        return siblings.contains { pattern in names.contains { matches(pattern, $0) } }
    }

    static func isIgnored(_ path: String, ignorePaths: Set<String>, searchPaths: [String]) -> Bool {
        ignorePaths.contains(path)
            || ignorePaths.contains { ignored in
                path.hasPrefix(ignored + "/")
                    && !searchPaths.contains {
                        $0.hasPrefix(ignored + "/") && (path == $0 || path.hasPrefix($0 + "/"))
                    }
            }
    }

    /// git lists a folder whose whole content is ignored along with the folders inside it. Excluding
    /// that parent would take a listed folder out of the backup with it. A folder that a git pattern
    /// ignores itself has nothing listed inside, so it is not affected.
    static func holdsKeptFolder(_ path: String, ignorePaths: Set<String>, ignoredByGit: Set<String>) -> Bool {
        ignoredByGit.contains(path)
            && ignorePaths.contains { $0.hasPrefix(path + "/") && ignoredByGit.contains($0) }
    }

    private static func isDirectory(_ path: String) -> Bool {
        var directory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &directory) && directory.boolValue
    }

    static func isRealDirectory(_ path: String) -> Bool {
        let entry = withoutTrailingSlashes(path)
        guard let type = try? FileManager.default.attributesOfItem(atPath: entry)[.type] as? FileAttributeType else {
            return false
        }
        return type == .typeDirectory
    }

    /// With a trailing slash, the file system follows a link instead of reading the link itself.
    static func withoutTrailingSlashes(_ path: String) -> String {
        var trimmed = path
        while trimmed.count > 1, trimmed.hasSuffix("/") { trimmed.removeLast() }
        return trimmed
    }

    private static func isUnlistedHidden(_ path: String, searchPaths: [String]) -> Bool {
        guard (path as NSString).lastPathComponent.hasPrefix(".") else { return false }
        return !searchPaths.contains { $0 == path || $0.hasPrefix(path + "/") }
    }

    static func matches(_ pattern: String, _ name: String) -> Bool {
        let parts = pattern.components(separatedBy: "*")
        guard let first = parts.first, name.hasPrefix(first) else { return false }
        guard parts.count > 1, let last = parts.last else { return name == first }
        var rest = Substring(name.dropFirst(first.count))
        for part in parts.dropFirst().dropLast() {
            guard let range = rest.range(of: part) else { return false }
            rest = rest[range.upperBound...]
        }
        return rest.hasSuffix(last)
    }
}
