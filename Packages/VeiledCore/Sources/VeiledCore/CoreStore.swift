import Foundation

/// Reads and writes the core's own JSON files, importing the legacy files once.
///
/// The core files live in a `core` folder inside the data directory, so the legacy
/// `config.toml`, `config.json`, and `registry.json` beside it are only read, never rewritten.
public struct CoreStore {
    public let directory: URL
    let home: String
    private let fileManager = FileManager.default

    public init(directory: URL, home: String = NSHomeDirectory()) {
        self.directory = directory
        self.home = home
    }

    /// The data directory: `VEILED_CONFIG_DIR` when set, otherwise `~/.config/veiled`.
    public static func dataDirectory(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: String = NSHomeDirectory()
    ) -> URL {
        if let override = environment["VEILED_CONFIG_DIR"] {
            return URL(fileURLWithPath: override)
        }
        return URL(fileURLWithPath: home).appendingPathComponent(".config/veiled")
    }

    var coreConfigURL: URL { directory.appendingPathComponent("core/config.json") }
    var coreRegistryURL: URL { directory.appendingPathComponent("core/registry.json") }

    // MARK: Config

    /// Loads the config. On the first run it imports `config.toml` or else `config.json`,
    /// applies the scope migration, and writes the core file. Without any file it returns
    /// the defaults and writes nothing.
    public func loadConfig() throws -> Config {
        if let text = try read(coreConfigURL) {
            return try wrap(coreConfigURL) { try RawConfig(table: Self.table(json: text)).resolved(home: home) }
        }
        guard var raw = try legacyConfig() else { return RawConfig().resolved(home: home) }
        raw.migrate(home: home, fileManager: fileManager)
        try write(encode(raw), to: coreConfigURL)
        return raw.resolved(home: home)
    }

    public func saveConfig(_ config: Config) throws {
        var raw = RawConfig()
        raw.searchPaths = config.searchPaths
        raw.extraExclusions = config.extraExclusions
        raw.ignorePaths = config.ignorePaths
        raw.autoUpdate = config.autoUpdate
        raw.version = config.version
        raw.rules = config.rules
        try write(encode(raw), to: coreConfigURL)
    }

    private func legacyConfig() throws -> RawConfig? {
        let toml = directory.appendingPathComponent("config.toml")
        if fileManager.fileExists(atPath: toml.path) {
            let text = try String(contentsOf: toml, encoding: .utf8)
            return try wrap(toml) { try RawConfig(table: TOMLReader.parse(text)) }
        }
        let json = directory.appendingPathComponent("config.json")
        guard let text = try read(json), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return try wrap(json) { try RawConfig(legacy: Self.table(json: text)) }
    }

    private func encode(_ raw: RawConfig) throws -> Data {
        var object: [String: Any] = [:]
        func collapsed(_ paths: [String]?) -> [String]? { paths?.map { Paths.collapse($0, home: home) } }
        object["search_paths"] = collapsed(raw.searchPaths)
        object["extra_exclusions"] = collapsed(raw.extraExclusions)
        object["ignore_paths"] = collapsed(raw.ignorePaths)
        object["auto_update"] = raw.autoUpdate
        object["config_version"] = raw.version
        object["rules"] = raw.rules.map { ["name": $0.name, "siblings": $0.siblings] as [String: Any] }
        return try Self.json(object)
    }

    // MARK: Registry

    /// Loads the registry. On the first run it imports the legacy `registry.json` into the
    /// core file. A missing or empty legacy file gives an empty registry.
    public func loadRegistry() throws -> Registry {
        if let text = try read(coreRegistryURL) {
            return try wrap(coreRegistryURL) { try Registry(table: Self.table(json: text)) }
        }
        let legacy = directory.appendingPathComponent("registry.json")
        guard let text = try read(legacy), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return Registry()
        }
        let registry = try wrap(legacy) { try Registry(table: Self.table(json: text)) }
        try saveRegistry(registry)
        return registry
    }

    public func saveRegistry(_ registry: Registry) throws {
        var object: [String: Any] = ["paths": registry.paths]
        object["saved_bytes"] = registry.savedBytes
        object["last_update_check"] = registry.lastUpdateCheck
        try write(Self.json(object), to: coreRegistryURL)
    }

    // MARK: Files

    private func read(_ url: URL) throws -> String? {
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func write(_ data: Data, to url: URL) throws {
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    private func wrap<T>(_ url: URL, _ body: () throws -> T) throws -> T {
        do { return try body() } catch let error as CoreError {
            throw CoreError("failed to parse \(url.path): \(error.description)")
        }
    }

    private static func table(json text: String) throws -> [String: Value] {
        do {
            guard case .table(let table) = try JSONDecoder().decode(Value.self, from: Data(text.utf8)) else {
                throw CoreError("expected a JSON object")
            }
            return table
        } catch let error as CoreError {
            throw error
        } catch {
            throw CoreError("invalid JSON: \(error.localizedDescription)")
        }
    }

    private static func json(_ object: [String: Any]) throws -> Data {
        return try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }
}
