use std::fs;
use std::io::{Read as _, Seek, Write as _};
use std::path::{Path, PathBuf};

use fs2::FileExt;
use serde::{Deserialize, Serialize};

use crate::builtins;

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct Config {
    pub search_paths: Vec<String>,
    pub extra_exclusions: Vec<String>,
    pub ignore_paths: Vec<String>,
    pub auto_update: bool,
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
            search_paths: vec!["~/Projects".to_string(), "~/Developer".to_string()],
            extra_exclusions: vec![],
            ignore_paths: vec![
                "~/.Trash".to_string(),
                "~/Library".to_string(),
                "~/Downloads".to_string(),
            ],
            auto_update: true,
            rules: vec![],
        }
    }
}

#[derive(Deserialize)]
#[serde(default, rename_all = "camelCase")]
struct LegacyConfig {
    search_paths: Vec<String>,
    extra_exclusions: Vec<String>,
    ignore_paths: Vec<String>,
    auto_update: bool,
}

impl Default for LegacyConfig {
    fn default() -> Self {
        Self {
            search_paths: vec![],
            extra_exclusions: vec![],
            ignore_paths: vec![],
            auto_update: true,
        }
    }
}

impl From<LegacyConfig> for Config {
    fn from(legacy: LegacyConfig) -> Self {
        Self {
            search_paths: legacy.search_paths,
            extra_exclusions: legacy.extra_exclusions,
            ignore_paths: legacy.ignore_paths,
            auto_update: legacy.auto_update,
            rules: vec![],
        }
    }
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
    let Some(legacy) = read_json(&json_path)? else {
        return Ok(());
    };
    save_to(&legacy.into(), toml_path)?;
    fs::remove_file(&json_path)?;
    Ok(())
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

pub fn load() -> Result<Config, Box<dyn std::error::Error>> {
    load_from(&config_path()?)
}

pub fn load_from(path: &Path) -> Result<Config, Box<dyn std::error::Error>> {
    migrate_json(path)?;

    let mut config = if path.exists() {
        let content = fs::read_to_string(path)?;
        parse(path, &content)?
    } else {
        let config = Config::default();
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent)?;
        }
        fs::write(path, toml::to_string_pretty(&config)?)?;
        config
    };

    expand_paths(&mut config);
    Ok(config)
}

pub struct LockedConfig {
    file: fs::File,
    path: PathBuf,
}

impl LockedConfig {
    fn acquire(path: &Path) -> Result<Self, Box<dyn std::error::Error>> {
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent)?;
        }
        // Before opening: `create(true)` would leave an empty config.toml behind.
        migrate_json(path)?;
        let file = fs::OpenOptions::new()
            .read(true)
            .write(true)
            .create(true)
            .truncate(false)
            .open(path)?;
        file.lock_exclusive()?;
        Ok(Self {
            file,
            path: path.to_path_buf(),
        })
    }

    pub fn load(&mut self) -> Result<Config, Box<dyn std::error::Error>> {
        self.file.rewind()?;
        let metadata = self.file.metadata()?;

        if metadata.len() == 0 {
            let mut config = Config::default();
            expand_paths(&mut config);
            return Ok(config);
        }

        let mut content = String::new();
        self.file.read_to_string(&mut content)?;
        let mut config = parse(&self.path, &content)?;
        expand_paths(&mut config);
        Ok(config)
    }

    pub fn save(&mut self, config: &Config) -> Result<(), Box<dyn std::error::Error>> {
        let mut collapsed = config.clone();
        collapse_paths(&mut collapsed);
        let content = toml::to_string_pretty(&collapsed)?;
        self.file.set_len(0)?;
        self.file.rewind()?;
        self.file.write_all(content.as_bytes())?;
        self.file.sync_data()?;
        Ok(())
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
        assert_eq!(config.search_paths.len(), 2);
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

        let mut config = Config::default();
        config.extra_exclusions = vec!["/Users/dev/cache".to_string()];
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
        assert_eq!(config.search_paths.len(), 2);
        assert_eq!(config.ignore_paths.len(), 3);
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

        let mut config = Config::default();
        config.search_paths = vec![format!("{home}/Projects")];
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

        let mut config = Config::default();
        config.extra_exclusions = vec![format!("{home}/cache")];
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

        assert_eq!(config.search_paths.len(), 2);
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
