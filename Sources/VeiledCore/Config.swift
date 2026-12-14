import Foundation

/// A folder name the person adds to the known artifact names.
public struct Rule: Equatable, Sendable {
    public var name: String
    public var siblings: [String]

    public init(name: String, siblings: [String] = []) {
        self.name = name
        self.siblings = siblings
    }

    /// Why the config would reject the rule, or nil when it would accept it.
    /// One reason per check: the name is required, may not contain a slash, and
    /// may not be a builtin name.
    public var problem: RuleError? {
        if name.isEmpty { return .emptyName }
        if name.contains("/") { return .slashInName }
        if Builtins.siblings(of: name) != nil { return .builtinName }
        return nil
    }
}

/// The reason a custom rule is invalid, one case per field check.
public enum RuleError: Error, Equatable, Sendable {
    case emptyName
    case slashInName
    case builtinName

    /// The reason in the words the config parse reports.
    var reason: String {
        switch self {
        case .emptyName: "has an empty name"
        case .slashInName: "has a slash in its name"
        case .builtinName: "uses a name already on the Veiled list"
        }
    }
}

/// The settings. Paths are absolute after load; save writes the `~` notation back.
public struct Config: Equatable, Sendable {
    public static let currentVersion = 2

    public var searchPaths: [String]
    public var extraExclusions: [String]
    public var ignorePaths: [String]
    public var autoUpdate: Bool
    /// Migration marker. A config that was loaded without it stays without it.
    public var version: Int?
    public var rules: [Rule]

    public init(
        searchPaths: [String] = ["~"],
        extraExclusions: [String] = [],
        ignorePaths: [String] = Config.defaultIgnorePaths,
        autoUpdate: Bool = true,
        version: Int? = nil,
        rules: [Rule] = []
    ) {
        self.searchPaths = searchPaths
        self.extraExclusions = extraExclusions
        self.ignorePaths = ignorePaths
        self.autoUpdate = autoUpdate
        self.version = version
        self.rules = rules
    }

    public static let mediaPaths = ["~/Music", "~/Movies", "~/Pictures"]
    public static let defaultIgnorePaths = ["~/.Trash", "~/Library", "~/Downloads"] + mediaPaths
}

/// The keys a file actually holds, so a missing key stays distinguishable from a default.
struct RawConfig {
    var searchPaths: [String]?
    var extraExclusions: [String]?
    var ignorePaths: [String]?
    var autoUpdate: Bool?
    var version: Int?
    var rules: [Rule] = []

    static let legacyKeys = [
        "searchPaths": "search_paths",
        "extraExclusions": "extra_exclusions",
        "ignorePaths": "ignore_paths",
        "autoUpdate": "auto_update",
    ]

    init() {}

    /// Reads a table with snake_case keys. Unknown top-level keys are accepted; unknown keys
    /// inside a rule are not.
    init(table: [String: Value]) throws {
        searchPaths = try Self.strings(table, "search_paths")
        extraExclusions = try Self.strings(table, "extra_exclusions")
        ignorePaths = try Self.strings(table, "ignore_paths")
        if let value = table["auto_update"] {
            guard case .bool(let flag) = value else { throw CoreError("auto_update must be a boolean") }
            autoUpdate = flag
        }
        if let value = table["config_version"] {
            guard case .int(let number) = value else { throw CoreError("config_version must be an integer") }
            version = number
        }
        if let value = table["rules"] {
            guard case .array(let items) = value else { throw CoreError("rules must be an array of tables") }
            rules = try items.map(Self.rule)
        }
    }

    /// Reads a legacy `config.json`, whose keys are camelCase.
    init(legacy table: [String: Value]) throws {
        var renamed: [String: Value] = [:]
        for (key, value) in table {
            renamed[Self.legacyKeys[key] ?? key] = value
        }
        try self.init(table: renamed)
    }

    private static func strings(_ table: [String: Value], _ key: String) throws -> [String]? {
        guard let value = table[key] else { return nil }
        guard case .array(let items) = value else { throw CoreError("\(key) must be an array of strings") }
        return try items.map {
            guard case .string(let text) = $0 else { throw CoreError("\(key) must be an array of strings") }
            return text
        }
    }

    private static func rule(_ value: Value) throws -> Rule {
        guard case .table(let table) = value else { throw CoreError("a rule must be a table") }
        if let unknown = table.keys.first(where: { $0 != "name" && $0 != "siblings" }) {
            throw CoreError("rule has an unknown field '\(unknown)'")
        }
        guard let nameValue = table["name"] else { throw CoreError("a rule has no name") }
        guard case .string(let name) = nameValue else { throw CoreError("a rule name must be a string") }
        let siblings = try strings(table, "siblings") ?? []
        if let problem = Rule(name: name, siblings: siblings).problem {
            throw CoreError("rule \"\(name)\" \(problem.reason)")
        }
        return Rule(name: name, siblings: siblings)
    }

    /// Moves a config on the old default scope to the home folder and marks it. A marked config
    /// never migrates again.
    mutating func migrate(home: String, fileManager: FileManager = .default) {
        guard version == nil else { return }
        defer { version = Config.currentVersion }

        let old = ["~/Projects", "~/Developer"]
        let current = searchPaths.map { Set($0.map { Paths.expand($0, home: home) }) }
        guard current == nil || current == Set(old.map { Paths.expand($0, home: home) }) else { return }

        let linked = old.filter { Paths.linksOutsideHome(Paths.expand($0, home: home), home: home, fileManager: fileManager) }
        if let existing = searchPaths {
            let kept = existing.filter { path in linked.contains { Paths.expand($0, home: home) == Paths.expand(path, home: home) } }
            searchPaths = ["~"] + kept
        } else if !linked.isEmpty {
            searchPaths = ["~"] + linked
        }

        if var ignored = ignorePaths {
            for media in Config.mediaPaths where !ignored.contains(where: { Paths.expand($0, home: home) == Paths.expand(media, home: home) }) {
                ignored.append(media)
            }
            ignorePaths = ignored
        }
    }

    func resolved(home: String) -> Config {
        var config = Config(rules: rules)
        if let searchPaths { config.searchPaths = searchPaths }
        if let extraExclusions { config.extraExclusions = extraExclusions }
        if let ignorePaths { config.ignorePaths = ignorePaths }
        if let autoUpdate { config.autoUpdate = autoUpdate }
        config.version = version
        config.searchPaths = config.searchPaths.map { Paths.expand($0, home: home) }
        config.extraExclusions = config.extraExclusions.map { Paths.expand($0, home: home) }
        config.ignorePaths = config.ignorePaths.map { Paths.expand($0, home: home) }
        return config
    }
}

enum Paths {
    static func expand(_ path: String, home: String) -> String {
        if path == "~" { return home }
        if path.hasPrefix("~/") { return home + "/" + path.dropFirst(2) }
        return path
    }

    static func collapse(_ path: String, home: String) -> String {
        if path == home { return "~" }
        if path.hasPrefix(home + "/") { return "~/" + path.dropFirst(home.count + 1) }
        return path
    }

    static func linksOutsideHome(_ path: String, home: String, fileManager: FileManager) -> Bool {
        guard (try? fileManager.destinationOfSymbolicLink(atPath: path)) != nil else { return false }
        // The home folder is resolved too: it may itself sit behind a link.
        let resolvedHome = URL(fileURLWithPath: home).resolvingSymlinksInPath().path
        let target = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        guard fileManager.fileExists(atPath: target) else { return false }
        return target != resolvedHome && !target.hasPrefix(resolvedHome + "/")
    }
}
