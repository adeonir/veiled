use std::collections::HashSet;
use std::fs;
use std::io::{Read as _, Seek, Write as _};
use std::path::{Path, PathBuf};

use fs2::FileExt;
use serde::{Deserialize, Serialize};
use toml_edit::{Array, DocumentMut, Value};

use crate::builtins;

const CONFIG_VERSION: i64 = 2;
const OLD_SEARCH_PATHS: [&str; 2] = ["~/Projects", "~/Developer"];
const MEDIA_PATHS: [&str; 3] = ["~/Music", "~/Movies", "~/Pictures"];

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct Config {
    pub search_paths: Vec<String>,
    pub extra_exclusions: Vec<String>,
    pub ignore_paths: Vec<String>,
    pub auto_update: bool,
    /// Migration marker. An existing file without it must stay without it.
    #[serde(rename = "config_version", skip_serializing_if = "Option::is_none")]
    pub version: Option<i64>,
    // Last field: TOML writes tables after plain values.
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub rules: Vec<Rule>,
}

/// A folder name the person adds to the known artifact names.
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Rule {
    pub name: String,
    #[serde(default)]
    pub siblings: Vec<String>,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            search_paths: vec!["~".to_string()],
            extra_exclusions: vec![],
            ignore_paths: ["~/.Trash", "~/Library", "~/Downloads"]
                .into_iter()
                .chain(MEDIA_PATHS)
                .map(String::from)
                .collect(),
            auto_update: true,
            version: None,
            rules: vec![],
        }
    }
}

/// Keys absent from the JSON stay absent from the TOML, so the same defaults and
/// migration rules apply to both formats.
#[derive(Serialize, Deserialize)]
#[serde(rename_all(deserialize = "camelCase"))]
struct LegacyConfig {
    #[serde(skip_serializing_if = "Option::is_none")]
    search_paths: Option<Vec<String>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    extra_exclusions: Option<Vec<String>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    ignore_paths: Option<Vec<String>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    auto_update: Option<bool>,
}

fn config_path() -> Result<PathBuf, Box<dyn std::error::Error>> {
    if let Ok(dir) = std::env::var("VEILED_CONFIG_DIR") {
        return Ok(PathBuf::from(dir).join("config.toml"));
    }
    let home = dirs::home_dir().ok_or("could not determine home directory")?;
    Ok(home.join(".config/veiled/config.toml"))
}

pub fn expand_tilde(path: &str) -> PathBuf {
    if let Some(home) = dirs::home_dir() {
        if path == "~" {
            return home;
        }
        if let Some(rest) = path.strip_prefix("~/") {
            return home.join(rest);
        }
    }
    PathBuf::from(path)
}

pub fn collapse_tilde(path: &str) -> String {
    if let Some(home) = dirs::home_dir() {
        let home_str = home.to_string_lossy();
        if path == home_str {
            return "~".to_string();
        }
        let prefix = format!("{home_str}/");
        if let Some(rest) = path.strip_prefix(&prefix) {
            return format!("~/{rest}");
        }
    }
    path.to_string()
}

fn collapse_paths(config: &mut Config) {
    for path in &mut config.search_paths {
        *path = collapse_tilde(path);
    }
    for path in &mut config.extra_exclusions {
        *path = collapse_tilde(path);
    }
    for path in &mut config.ignore_paths {
        *path = collapse_tilde(path);
    }
}

fn expand_paths(config: &mut Config) {
    for path in &mut config.search_paths {
        *path = expand_tilde(path).to_string_lossy().into_owned();
    }
    for path in &mut config.extra_exclusions {
        *path = expand_tilde(path).to_string_lossy().into_owned();
    }
    for path in &mut config.ignore_paths {
        *path = expand_tilde(path).to_string_lossy().into_owned();
    }
}

fn parse_error(path: &Path, error: &dyn std::fmt::Display) -> Box<dyn std::error::Error> {
    format!("failed to parse {}: {error}", path.display()).into()
}

fn parse(path: &Path, content: &str) -> Result<Config, Box<dyn std::error::Error>> {
    let config: Config = toml::from_str(content).map_err(|e| parse_error(path, &e))?;
    for rule in &config.rules {
        let problem = if rule.name.is_empty() {
            "has an empty name"
        } else if rule.name.contains('/') {
            "has a slash in its name"
        } else if builtins::siblings_of(&rule.name).is_some() {
            "uses a name already on the Veiled list"
        } else {
            continue;
        };
        let error = format!("rule {:?} {problem}", rule.name);
        return Err(parse_error(path, &error));
    }
    Ok(config)
}

/// Reads a `config.json`, returning `None` when it is missing or empty.
fn read_json(path: &Path) -> Result<Option<LegacyConfig>, Box<dyn std::error::Error>> {
    if !path.exists() {
        return Ok(None);
    }
    let content = fs::read_to_string(path)?;
    if content.trim().is_empty() {
        return Ok(None);
    }
    serde_json::from_str(&content)
        .map(Some)
        .map_err(|e| parse_error(path, &e))
}

/// Validates the config on disk without creating, converting, or writing any file.
pub fn check() -> Result<(), Box<dyn std::error::Error>> {
    let path = config_path()?;
    if path.exists() {
        parse(&path, &fs::read_to_string(&path)?)?;
    } else {
        read_json(&path.with_file_name("config.json"))?;
    }
    Ok(())
}

/// Converts a `config.json` into `toml_path` when the latter does not exist yet.
fn migrate_json(toml_path: &Path) -> Result<(), Box<dyn std::error::Error>> {
    let json_path = toml_path.with_file_name("config.json");
    if toml_path.exists() {
        return Ok(());
    }
    let Some(content) = converted_json(&json_path)? else {
        return Ok(());
    };
    if let Some(parent) = toml_path.parent() {
        fs::create_dir_all(parent)?;
    }
    fs::write(toml_path, content)?;
    fs::remove_file(&json_path)?;
    Ok(())
}

/// The TOML content of a `config.json`, or `None` when it is missing or empty.
fn converted_json(json_path: &Path) -> Result<Option<String>, Box<dyn std::error::Error>> {
    let Some(mut legacy) = read_json(json_path)? else {
        return Ok(None);
    };
    for paths in [
        &mut legacy.search_paths,
        &mut legacy.extra_exclusions,
        &mut legacy.ignore_paths,
    ]
    .into_iter()
    .flatten()
    {
        for path in paths {
            *path = collapse_tilde(path);
        }
    }
    Ok(Some(toml::to_string_pretty(&legacy)?))
}

pub fn save_to(config: &Config, path: &Path) -> Result<(), Box<dyn std::error::Error>> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let mut collapsed = config.clone();
    collapse_paths(&mut collapsed);
    fs::write(path, toml::to_string_pretty(&collapsed)?)?;
    Ok(())
}

fn create_if_missing(path: &Path) -> Result<(), Box<dyn std::error::Error>> {
    if path.exists() {
        return Ok(());
    }
    let config = Config {
        version: Some(CONFIG_VERSION),
        ..Config::default()
    };
    save_to(&config, path)
}

/// The config that `load` would return after `migrate`, without writing any file.
pub fn preview() -> Result<Config, Box<dyn std::error::Error>> {
    preview_from(&config_path()?)
}

fn preview_from(path: &Path) -> Result<Config, Box<dyn std::error::Error>> {
    let content = if path.exists() {
        Some(fs::read_to_string(path)?)
    } else {
        converted_json(&path.with_file_name("config.json"))?
    };
    let mut config = match content {
        Some(content) => {
            let migrated = migrated_content(path, &content)?;
            parse(path, migrated.as_deref().unwrap_or(&content))?
        }
        None => Config::default(),
    };
    expand_paths(&mut config);
    Ok(config)
}

/// Moves a config on the old default scope to the home folder and marks it.
pub fn migrate() -> Result<(), Box<dyn std::error::Error>> {
    migrate_file(&config_path()?)
}

fn migrate_file(path: &Path) -> Result<(), Box<dyn std::error::Error>> {
    migrate_json(path)?;
    // A missing file is created already marked. Reading before locking keeps a
    // read-only file that needs no migration usable.
    if !path.exists() || migrated_content(path, &fs::read_to_string(path)?)?.is_none() {
        return Ok(());
    }

    let mut guard = LockedConfig::acquire(path)
        .map_err(|e| format!("failed to migrate {}: {e}", path.display()))?;
    let original = guard.read()?;
    let Some(content) = migrated_content(path, &original)? else {
        return Ok(());
    };
    if let Err(e) = guard.write(&content) {
        // Best effort: the write error is the one worth reporting.
        let _ = guard.write(&original);
        return Err(format!("failed to migrate {}: {e}", path.display()).into());
    }
    Ok(())
}

/// Returns the migrated file content, or `None` when the file is already marked.
/// The document is edited in place to keep comments and unknown keys.
fn migrated_content(
    path: &Path,
    content: &str,
) -> Result<Option<String>, Box<dyn std::error::Error>> {
    let config = parse(path, content)?;
    if config.version.is_some() {
        return Ok(None);
    }
    let mut document: DocumentMut = content.parse().map_err(|e| parse_error(path, &e))?;

    let has_search_paths = document.contains_key("search_paths");
    let scope: HashSet<PathBuf> = config
        .search_paths
        .iter()
        .map(|p| expand_tilde(p))
        .collect();
    let old_scope: HashSet<PathBuf> = OLD_SEARCH_PATHS.map(expand_tilde).into();

    if !has_search_paths || scope == old_scope {
        let linked: Vec<&str> = OLD_SEARCH_PATHS
            .into_iter()
            .filter(|p| links_outside_home(&expand_tilde(p)))
            .collect();

        if let Some(array) = document
            .get_mut("search_paths")
            .and_then(|item| item.as_array_mut())
        {
            replace_with_home(array, &linked);
        } else if !linked.is_empty() {
            let paths: Array = std::iter::once("~").chain(linked).collect();
            document["search_paths"] = toml_edit::value(paths);
        }

        if let Some(array) = document
            .get_mut("ignore_paths")
            .and_then(|item| item.as_array_mut())
        {
            add_missing_paths(array, &MEDIA_PATHS);
        }
    }

    document["config_version"] = toml_edit::value(CONFIG_VERSION);
    Ok(Some(document.to_string()))
}

fn links_outside_home(path: &Path) -> bool {
    // The home folder is resolved too: it may itself sit behind a link.
    let Some(Ok(home)) = dirs::home_dir().map(fs::canonicalize) else {
        return false;
    };
    path.is_symlink() && fs::canonicalize(path).is_ok_and(|target| !target.starts_with(home))
}

fn decor_prefix(value: &Value) -> &str {
    value
        .decor()
        .prefix()
        .and_then(|raw| raw.as_str())
        .unwrap_or_default()
}

fn decor_suffix(value: &Value) -> &str {
    value
        .decor()
        .suffix()
        .and_then(|raw| raw.as_str())
        .unwrap_or_default()
}

/// The line break and indentation before a value, or `fallback` on a single line.
fn indentation(prefix: &str, fallback: &str) -> String {
    prefix
        .rfind('\n')
        .map_or_else(|| fallback.to_string(), |i| prefix[i..].to_string())
}

/// Replaces every item not listed in `keep` with `~`. `toml_edit` drops the
/// comments of a removed item, so they are moved above `~`.
fn replace_with_home(array: &mut Array, keep: &[&str]) {
    let keep: Vec<PathBuf> = keep.iter().map(|p| expand_tilde(p)).collect();
    let first_prefix = array
        .get(0)
        .map(decor_prefix)
        .unwrap_or_default()
        .to_string();
    let last_suffix = array.iter().last().map(decor_suffix).unwrap_or_default();
    let closes_on_new_line = last_suffix.contains('\n');

    let mut comments = Vec::new();
    let mut index = 0;
    while index < array.len() {
        let kept = array
            .get(index)
            .and_then(Value::as_str)
            .is_some_and(|p| keep.contains(&expand_tilde(p)));
        if kept {
            index += 1;
            continue;
        }
        let removed = array.remove(index);
        comments.extend(
            [decor_prefix(&removed), decor_suffix(&removed)]
                .into_iter()
                .flat_map(str::lines)
                .map(str::trim)
                .filter(|line| line.starts_with('#'))
                .map(String::from),
        );
    }

    let prefix = if comments.is_empty() {
        indentation(&first_prefix, "")
    } else {
        let indent = indentation(&first_prefix, "\n    ");
        let lines = comments.join(&indent);
        format!("{indent}{lines}{indent}")
    };
    let suffix = if array.is_empty() && closes_on_new_line {
        "\n"
    } else {
        ""
    };
    array.insert_formatted(0, Value::from("~").decorated(prefix, suffix));
    if let Some(next) = array.get_mut(1)
        && decor_prefix(next).is_empty()
    {
        next.decor_mut().set_prefix(" ");
    }
}

fn add_missing_paths(array: &mut Array, paths: &[&str]) {
    for path in paths {
        let expanded = expand_tilde(path);
        if array
            .iter()
            .filter_map(Value::as_str)
            .any(|p| expand_tilde(p) == expanded)
        {
            continue;
        }

        let trailing_comma = array.trailing_comma();
        let mut prefix = String::new();
        let mut suffix = String::new();
        if let Some(last) = array.len().checked_sub(1).and_then(|i| array.get_mut(i)) {
            prefix = indentation(decor_prefix(last), " ");
            // Without a trailing comma, the last suffix holds that line's comment
            // and the break before `]`: the comment stays on its line.
            let old_suffix = decor_suffix(last).to_string();
            if !trailing_comma && old_suffix.contains('\n') {
                last.decor_mut().set_suffix("");
                if old_suffix.contains('#') {
                    prefix = format!("{}{prefix}", old_suffix.trim_end());
                }
                suffix = "\n".to_string();
            }
        }
        array.push_formatted(Value::from(*path).decorated(prefix, suffix));
    }
}

pub fn load() -> Result<Config, Box<dyn std::error::Error>> {
    load_from(&config_path()?)
}

pub fn load_from(path: &Path) -> Result<Config, Box<dyn std::error::Error>> {
    migrate_json(path)?;

    create_if_missing(path)?;
    let content = fs::read_to_string(path)?;
    let mut config = parse(path, &content)?;

    expand_paths(&mut config);
    Ok(config)
}

pub struct LockedConfig {
    file: fs::File,
    path: PathBuf,
    /// Set for an unmarked file without `search_paths`: saving the default there
    /// would make the next migration take it for a custom scope.
    omit_search_paths: bool,
}

impl LockedConfig {
    fn acquire(path: &Path) -> Result<Self, Box<dyn std::error::Error>> {
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent)?;
        }
        // Before opening: `create(true)` would leave an empty config.toml behind.
        migrate_json(path)?;
        create_if_missing(path)?;
        let file = fs::OpenOptions::new().read(true).write(true).open(path)?;
        file.lock_exclusive()?;
        Ok(Self {
            file,
            path: path.to_path_buf(),
            omit_search_paths: false,
        })
    }

    fn read(&mut self) -> Result<String, Box<dyn std::error::Error>> {
        self.file.rewind()?;
        let mut content = String::new();
        self.file.read_to_string(&mut content)?;
        Ok(content)
    }

    fn write(&mut self, content: &str) -> Result<(), Box<dyn std::error::Error>> {
        self.file.set_len(0)?;
        self.file.rewind()?;
        self.file.write_all(content.as_bytes())?;
        self.file.sync_data()?;
        Ok(())
    }

    pub fn load(&mut self) -> Result<Config, Box<dyn std::error::Error>> {
        let content = self.read()?;
        let mut config = parse(&self.path, &content)?;
        let document: DocumentMut = content.parse().map_err(|e| parse_error(&self.path, &e))?;
        self.omit_search_paths = config.version.is_none() && !document.contains_key("search_paths");
        expand_paths(&mut config);
        Ok(config)
    }

    pub fn save(&mut self, config: &Config) -> Result<(), Box<dyn std::error::Error>> {
        let mut collapsed = config.clone();
        collapse_paths(&mut collapsed);
        let mut content = toml::to_string_pretty(&collapsed)?;
        if self.omit_search_paths {
            let mut document: DocumentMut = content.parse()?;
            document.remove("search_paths");
            content = document.to_string();
        }
        self.write(&content)
    }
}

impl Config {
    pub fn locked() -> Result<LockedConfig, Box<dyn std::error::Error>> {
        LockedConfig::acquire(&config_path()?)
    }

    #[cfg(test)]
    pub fn locked_at(path: &Path) -> Result<LockedConfig, Box<dyn std::error::Error>> {
        LockedConfig::acquire(path)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::TempDir;

    #[test]
    fn creates_default_config_when_missing() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("config.toml");

        let config = load_from(&path).unwrap();

        assert!(path.exists());
        assert_eq!(config.search_paths.len(), 1);
        assert!(config.auto_update);
    }

    #[test]
    fn default_config_is_toml_format() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("config.toml");

        load_from(&path).unwrap();

        let content = fs::read_to_string(&path).unwrap();
        assert!(content.contains("search_paths"));
        assert!(content.contains("auto_update"));
        assert!(!content.contains("searchPaths"));
    }

    #[test]
    fn loads_existing_toml_config() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("config.toml");

        let custom = "search_paths = [\"~/Code\", \"~/Work\"]\nextra_exclusions = []\nignore_paths = []\nauto_update = false\n";
        fs::write(&path, custom).unwrap();

        let config = load_from(&path).unwrap();

        assert_eq!(config.search_paths.len(), 2);
        assert!(!config.auto_update);
    }

    #[test]
    fn expands_tilde_in_paths() {
        let home = dirs::home_dir().unwrap();
        let expanded = expand_tilde("~/Projects");

        assert_eq!(expanded, home.join("Projects"));
    }

    #[test]
    fn expands_bare_tilde() {
        let home = dirs::home_dir().unwrap();
        let expanded = expand_tilde("~");

        assert_eq!(expanded, home);
    }

    #[test]
    fn leaves_absolute_paths_unchanged() {
        let expanded = expand_tilde("/usr/local/bin");

        assert_eq!(expanded, PathBuf::from("/usr/local/bin"));
    }

    #[test]
    fn expands_tilde_in_config_paths() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("config.toml");

        let config = load_from(&path).unwrap();
        let home = dirs::home_dir().unwrap().to_string_lossy().into_owned();

        assert!(
            config.search_paths[0].starts_with(&home),
            "expected path to start with home dir, got: {}",
            config.search_paths[0]
        );
        assert!(!config.search_paths[0].contains('~'));
    }

    #[test]
    fn rejects_malformed_config() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("config.toml");

        fs::write(&path, "{{invalid toml").unwrap();

        assert!(load_from(&path).is_err());
        assert_eq!(fs::read_to_string(&path).unwrap(), "{{invalid toml");
    }

    #[test]
    fn save_and_load_roundtrip() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("config.toml");

        let config = Config {
            extra_exclusions: vec!["/Users/dev/cache".to_string()],
            ..Config::default()
        };
        save_to(&config, &path).unwrap();

        let loaded = load_from(&path).unwrap();

        assert_eq!(loaded.extra_exclusions.len(), 1);
        assert!(loaded.auto_update);
    }

    #[test]
    fn save_creates_parent_dirs() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("nested/dir/config.toml");

        let config = Config::default();
        save_to(&config, &path).unwrap();

        assert!(path.exists());
    }

    #[test]
    fn handles_partial_config_with_defaults() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("config.toml");

        fs::write(&path, "auto_update = false\n").unwrap();

        let config = load_from(&path).unwrap();

        assert!(!config.auto_update);
        assert_eq!(config.search_paths.len(), 1);
        assert_eq!(config.ignore_paths.len(), 6);
    }

    #[test]
    fn migrates_json_to_toml() {
        let dir = TempDir::new().unwrap();
        let json_path = dir.path().join("config.json");
        let toml_path = dir.path().join("config.toml");

        let json = r#"{
            "searchPaths": ["~/Code"],
            "extraExclusions": ["/tmp/cache"],
            "ignorePaths": ["~/Library"],
            "autoUpdate": false
        }"#;
        fs::write(&json_path, json).unwrap();

        let config = load_from(&toml_path).unwrap();

        assert!(!json_path.exists());
        assert!(toml_path.exists());
        assert_eq!(config.search_paths.len(), 1);
        assert!(!config.auto_update);
        assert_eq!(config.extra_exclusions.len(), 1);
    }

    #[test]
    fn collapse_tilde_replaces_home_prefix() {
        let home = dirs::home_dir().unwrap().to_string_lossy().into_owned();
        let path = format!("{home}/Projects/app");

        assert_eq!(collapse_tilde(&path), "~/Projects/app");
    }

    #[test]
    fn collapse_tilde_handles_bare_home() {
        let home = dirs::home_dir().unwrap().to_string_lossy().into_owned();

        assert_eq!(collapse_tilde(&home), "~");
    }

    #[test]
    fn collapse_tilde_leaves_non_home_paths_unchanged() {
        assert_eq!(collapse_tilde("/usr/local/bin"), "/usr/local/bin");
    }

    #[test]
    fn save_preserves_tilde_notation() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("config.toml");
        let home = dirs::home_dir().unwrap().to_string_lossy().into_owned();

        let config = Config {
            search_paths: vec![format!("{home}/Projects")],
            ..Config::default()
        };
        save_to(&config, &path).unwrap();

        let content = fs::read_to_string(&path).unwrap();
        assert!(content.contains("~/Projects"));
        assert!(!content.contains(&home));
    }

    #[test]
    fn save_and_load_roundtrip_preserves_tilde() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("config.toml");
        let home = dirs::home_dir().unwrap().to_string_lossy().into_owned();

        let config = Config {
            extra_exclusions: vec![format!("{home}/cache")],
            ..Config::default()
        };
        save_to(&config, &path).unwrap();

        let content = fs::read_to_string(&path).unwrap();
        assert!(content.contains("~/cache"));

        let loaded = load_from(&path).unwrap();
        assert_eq!(loaded.extra_exclusions[0], format!("{home}/cache"));
    }

    #[test]
    fn migration_skipped_when_toml_exists() {
        let dir = TempDir::new().unwrap();
        let json_path = dir.path().join("config.json");
        let toml_path = dir.path().join("config.toml");

        fs::write(&json_path, r#"{"autoUpdate": false}"#).unwrap();
        fs::write(&toml_path, "auto_update = true\n").unwrap();

        let config = load_from(&toml_path).unwrap();

        assert!(json_path.exists());
        assert!(config.auto_update);
    }

    #[test]
    fn locked_load_save_roundtrip() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("config.toml");

        let mut guard = Config::locked_at(&path).unwrap();
        let mut config = guard.load().unwrap();
        config.auto_update = false;
        config.extra_exclusions = vec!["/Users/dev/cache".to_string()];
        guard.save(&config).unwrap();
        drop(guard);

        let mut guard = Config::locked_at(&path).unwrap();
        let loaded = guard.load().unwrap();

        assert!(!loaded.auto_update);
        assert_eq!(loaded.extra_exclusions.len(), 1);
    }

    #[test]
    fn locked_creates_defaults_when_empty() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("config.toml");

        let mut guard = Config::locked_at(&path).unwrap();
        let config = guard.load().unwrap();

        assert_eq!(config.search_paths.len(), 1);
        assert!(config.auto_update);
    }

    #[test]
    fn locked_rejects_malformed_toml() {
        let dir = TempDir::new().unwrap();
        let path = dir.path().join("config.toml");

        fs::write(&path, "{{invalid toml").unwrap();

        let mut guard = Config::locked_at(&path).unwrap();

        assert!(guard.load().is_err());
        assert_eq!(fs::read_to_string(&path).unwrap(), "{{invalid toml");
    }

    #[test]
    fn locked_migrates_json_to_toml() {
        let dir = TempDir::new().unwrap();
        let json_path = dir.path().join("config.json");
        let toml_path = dir.path().join("config.toml");

        let json = r#"{
            "searchPaths": ["~/Code"],
            "extraExclusions": ["/tmp/cache"],
            "ignorePaths": ["~/Library"],
            "autoUpdate": false
        }"#;
        fs::write(&json_path, json).unwrap();

        let mut guard = Config::locked_at(&toml_path).unwrap();
        let config = guard.load().unwrap();

        assert!(!json_path.exists());
        assert_eq!(config.search_paths.len(), 1);
        assert!(!config.auto_update);
        assert_eq!(config.extra_exclusions.len(), 1);
    }

    #[test]
    fn rejects_malformed_json() {
        let dir = TempDir::new().unwrap();
        let json_path = dir.path().join("config.json");
        let toml_path = dir.path().join("config.toml");

        fs::write(&json_path, "{{not valid json").unwrap();

        assert!(load_from(&toml_path).is_err());
        assert!(json_path.exists());
        assert!(!toml_path.exists());
    }

    #[test]
    fn locked_rejects_malformed_json() {
        let dir = TempDir::new().unwrap();
        let json_path = dir.path().join("config.json");
        let toml_path = dir.path().join("config.toml");

        fs::write(&json_path, "{{not valid json").unwrap();

        assert!(Config::locked_at(&toml_path).is_err());
        assert!(json_path.exists());
        assert!(!toml_path.exists());
    }
}

#[cfg(test)]
mod fuzz_tests {
    use super::*;
    use proptest::prelude::*;

    proptest! {
        #[test]
        fn expand_tilde_never_panics(data in "\\PC{0,256}") {
            let _ = expand_tilde(&data);
        }

        #[test]
        fn collapse_tilde_never_panics(data in "\\PC{0,256}") {
            let _ = collapse_tilde(&data);
        }
    }
}
