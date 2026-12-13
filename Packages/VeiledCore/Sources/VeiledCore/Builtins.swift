/// Known development artifact directory names, each with the sibling files that confirm it.
/// An empty list means the name alone decides. In a sibling, `*` matches any text.
public enum Builtins {
    static let directories: [String: [String]] = [
        "node_modules": [],
        ".next": [],
        ".nuxt": [],
        "dist": ["setup.py", "package.json"],
        "build": ["pubspec.yaml", "build.gradle", "build.gradle.kts", "setup.py"],
        "out": ["package.json"],
        ".turbo": [],
        ".cache": [],
        ".vite": [],
        ".vercel": [],
        ".output": [],
        ".parcel-cache": [],
        "coverage": ["package.json"],
        ".nyc_output": [],
        ".angular": ["angular.json"],
        ".svelte-kit": ["svelte.config.js"],
        ".yarn": [".yarnrc.yml"],
        "bower_components": ["bower.json"],
        "cdk.out": ["cdk.json"],
        ".venv": [],
        "venv": ["pyproject.toml", "requirements.txt"],
        "__pycache__": [],
        ".mypy_cache": [],
        ".pytest_cache": [],
        ".nox": ["noxfile.py"],
        ".tox": ["tox.ini"],
        "__pypackages__": ["pyproject.toml"],
        "renv": ["renv.lock"],
        "target": ["deps.edn", "project.clj", "pom.xml", "Cargo.toml", "build.sbt", "plugins.sbt"],
        ".gradle": [],
        ".cpcache": ["deps.edn"],
        ".shadow-cljs": ["shadow-cljs.edn"],
        "vendor": ["go.mod", "composer.json", "Gemfile"],
        "Pods": [],
        ".build": [],
        "Carthage": ["Cartfile"],
        "DerivedData": ["*.xcodeproj"],
        "bin": ["*.csproj", "*.fsproj"],
        "obj": ["*.csproj", "*.fsproj"],
        ".dart_tool": ["pubspec.yaml"],
        ".packages": ["pubspec.yaml"],
        "_build": ["mix.exs", "dune-project"],
        "deps": ["mix.exs"],
        "elm-stuff": ["elm.json"],
        ".godot": ["project.godot"],
        ".stack-work": ["stack.yaml"],
        ".zig-cache": ["build.zig"],
        "zig-out": ["build.zig"],
        ".terraform": [".terraform.lock.hcl"],
        ".terraform.d": [".terraformrc"],
        ".terragrunt-cache": ["terragrunt.hcl"],
        ".direnv": [".envrc"],
        ".vagrant": ["Vagrantfile"],
        ".idea": [],
        "cache": ["workspace.yml"],
    ]

    /// The accepted siblings of a known artifact name, or nil for any other name.
    public static func siblings(of name: String) -> [String]? {
        directories[name]
    }

    /// The siblings that confirm a name, from the known names or the custom rules.
    /// Rules for the same name add up their siblings; a rule without siblings makes the name decide.
    public static func siblings(for name: String, rules: [Rule]) -> [String]? {
        if let known = siblings(of: name) { return known }
        var siblings: [String] = []
        var listed = false
        for rule in rules where rule.name == name {
            if rule.siblings.isEmpty { return [] }
            listed = true
            siblings += rule.siblings
        }
        return listed ? siblings : nil
    }
}
