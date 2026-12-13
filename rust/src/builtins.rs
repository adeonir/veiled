use crate::config::Rule;

/// Known development artifact directory names, each with the sibling files that
/// confirm it.
///
/// An empty list means the name alone decides. A generic name is an artifact
/// only when at least one of its siblings exists in the same parent folder. In a
/// sibling, `*` matches any text.
const BUILTIN_DIRS: &[(&str, &[&str])] = &[
    // JavaScript / TypeScript
    ("node_modules", &[]),
    (".next", &[]),
    (".nuxt", &[]),
    ("dist", &["setup.py", "package.json"]),
    (
        "build",
        &[
            "pubspec.yaml",
            "build.gradle",
            "build.gradle.kts",
            "setup.py",
        ],
    ),
    ("out", &["package.json"]),
    (".turbo", &[]),
    (".cache", &[]),
    (".vite", &[]),
    (".vercel", &[]),
    (".output", &[]),
    (".parcel-cache", &[]),
    ("coverage", &["package.json"]),
    (".nyc_output", &[]),
    (".angular", &["angular.json"]),
    (".svelte-kit", &["svelte.config.js"]),
    (".yarn", &[".yarnrc.yml"]),
    ("bower_components", &["bower.json"]),
    ("cdk.out", &["cdk.json"]),
    // Python
    (".venv", &[]),
    ("venv", &["pyproject.toml", "requirements.txt"]),
    ("__pycache__", &[]),
    (".mypy_cache", &[]),
    (".pytest_cache", &[]),
    (".nox", &["noxfile.py"]),
    (".tox", &["tox.ini"]),
    ("__pypackages__", &["pyproject.toml"]),
    // R
    ("renv", &["renv.lock"]),
    // Rust / Java / JVM / Clojure
    (
        "target",
        &[
            "deps.edn",
            "project.clj",
            "pom.xml",
            "Cargo.toml",
            "build.sbt",
            "plugins.sbt",
        ],
    ),
    (".gradle", &[]),
    (".cpcache", &["deps.edn"]),
    (".shadow-cljs", &["shadow-cljs.edn"]),
    // Go / PHP / Ruby
    ("vendor", &["go.mod", "composer.json", "Gemfile"]),
    // iOS / Swift
    ("Pods", &[]),
    (".build", &[]),
    ("Carthage", &["Cartfile"]),
    ("DerivedData", &["*.xcodeproj"]),
    // .NET
    ("bin", &["*.csproj", "*.fsproj"]),
    ("obj", &["*.csproj", "*.fsproj"]),
    // Other ecosystems
    (".dart_tool", &["pubspec.yaml"]),
    (".packages", &["pubspec.yaml"]),
    ("_build", &["mix.exs", "dune-project"]),
    ("deps", &["mix.exs"]),
    ("elm-stuff", &["elm.json"]),
    (".godot", &["project.godot"]),
    (".stack-work", &["stack.yaml"]),
    (".zig-cache", &["build.zig"]),
    ("zig-out", &["build.zig"]),
    // Infrastructure and environments
    (".terraform", &[".terraform.lock.hcl"]),
    (".terraform.d", &[".terraformrc"]),
    (".terragrunt-cache", &["terragrunt.hcl"]),
    (".direnv", &[".envrc"]),
    (".vagrant", &["Vagrantfile"]),
    // IDEs and misc
    (".idea", &[]),
    ("cache", &["workspace.yml"]),
];

/// The accepted siblings of a known artifact name, or `None` for any other name.
pub fn siblings_of(name: &str) -> Option<&'static [&'static str]> {
    BUILTIN_DIRS
        .iter()
        .find(|(builtin, _)| *builtin == name)
        .map(|(_, siblings)| *siblings)
}

/// The siblings that confirm a name, from the known names or the custom rules.
///
/// Rules for the same name add up their siblings. A rule without siblings makes
/// the name alone decide.
pub fn siblings_for<'a>(name: &str, rules: &'a [Rule]) -> Option<Vec<&'a str>> {
    if let Some(siblings) = siblings_of(name) {
        return Some(siblings.to_vec());
    }
    let mut siblings = Vec::new();
    let mut listed = false;
    for rule in rules.iter().filter(|rule| rule.name == name) {
        if rule.siblings.is_empty() {
            return Some(Vec::new());
        }
        listed = true;
        siblings.extend(rule.siblings.iter().map(String::as_str));
    }
    listed.then_some(siblings)
}

/// Whether the entries of the parent folder confirm an artifact with these siblings.
pub fn is_confirmed(siblings: &[&str], entries: &[String]) -> bool {
    siblings.is_empty()
        || siblings
            .iter()
            .any(|sibling| entries.iter().any(|entry| matches(sibling, entry)))
}

fn matches(pattern: &str, name: &str) -> bool {
    let mut parts = pattern.split('*');
    let Some(mut rest) = parts.next().and_then(|first| name.strip_prefix(first)) else {
        return false;
    };
    let Some(last) = parts.next_back() else {
        return rest.is_empty();
    };
    for part in parts {
        let Some(at) = rest.find(part) else {
            return false;
        };
        rest = &rest[at + part.len()..];
    }
    rest.ends_with(last)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matches_known_directory() {
        assert!(siblings_of("node_modules").is_some());
        assert!(siblings_of("target").is_some());
        assert!(siblings_of(".venv").is_some());
        assert!(siblings_of("Pods").is_some());
    }

    #[test]
    fn rejects_unknown_directory() {
        assert!(siblings_of("src").is_none());
        assert!(siblings_of("README.md").is_none());
        assert!(siblings_of("").is_none());
    }

    #[test]
    fn match_is_case_sensitive() {
        assert!(siblings_of("Node_Modules").is_none());
        assert!(siblings_of("TARGET").is_none());
    }
}
