import Foundation

/// Finds the directories to exclude from the backup: the git-ignored directories of repositories,
/// the folders the name search matches, and the extra exclusions.
public enum ArtifactScanner {
    /// The deduplicated, sorted union of the repository results, the name search results, and the
    /// extra exclusions that are existing directories. `home` is the folder the home protections apply to.
    public static func scan(config: Config, home: String = NSHomeDirectory()) -> [String] {
        let traversal = traverse(
            searchPaths: config.searchPaths, ignorePaths: config.ignorePaths, rules: config.rules, home: home)
        var paths = Set(traversal)
        for extra in config.extraExclusions where isDirectory(extra) { paths.insert(extra) }
        return paths.sorted()
    }

    static func traverse(searchPaths: [String], ignorePaths: [String], rules: [Rule], home: String) -> [String] {
        let ignored = Set(ignorePaths)
        var results: [String] = []
        var repositories: [String] = []
        var refused: [String] = []
        var stack = searchPaths
        let manager = FileManager.default

        while let directory = stack.popLast() {
            guard isDirectory(directory), !ignored.contains(directory) else { continue }
            // A dotfiles repository ignores personal data, so its .gitignore is not applied.
            if directory != home, GitScanner.isRepository(directory) { repositories.append(directory) }
            guard let names = try? manager.contentsOfDirectory(atPath: directory) else { continue }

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
                    refused.append(path)
                    stack.append(path)
                }
            }
        }

        let ignoredByGit = GitScanner.scan(repositories: repositories)
        results += ignoredByGit
        // A refused folder that git ignores is excluded after all, so nothing inside it is listed on its own.
        for folder in refused where ignoredByGit.contains(where: { folder == $0 || folder.hasPrefix($0 + "/") }) {
            results.removeAll { $0.hasPrefix(folder + "/") }
        }
        return results
    }

    private static func isDirectory(_ path: String) -> Bool {
        var directory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &directory) && directory.boolValue
    }

    /// A directory that is not a symlink.
    private static func isRealDirectory(_ path: String) -> Bool {
        guard let type = try? FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType else {
            return false
        }
        return type == .typeDirectory
    }

    /// A hidden directory is walked only when a search path is it or lies inside it.
    private static func isUnlistedHidden(_ path: String, searchPaths: [String]) -> Bool {
        guard (path as NSString).lastPathComponent.hasPrefix(".") else { return false }
        return !searchPaths.contains { $0 == path || $0.hasPrefix(path + "/") }
    }

    /// Whether a sibling pattern matches a file name; `*` matches any text.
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
