use std::collections::BTreeMap;
use std::ffi::OsString;
use std::fs;

use assert_cmd::Command;
use assert_cmd::cargo::cargo_bin_cmd;
use predicates::prelude::*;
use std::path::{Path, PathBuf};
use tempfile::{NamedTempFile, TempDir};

fn veiled() -> (Command, TempDir) {
    let dir = TempDir::new().unwrap();
    let mut cmd = cargo_bin_cmd!("veiled");
    cmd.env("VEILED_CONFIG_DIR", dir.path());
    (cmd, dir)
}

// -- help and version --

#[test]
fn help_displays_all_commands() {
    let (mut cmd, _dir) = veiled();
    cmd.arg("--help")
        .assert()
        .success()
        .stdout(predicate::str::contains("start"))
        .stdout(predicate::str::contains("stop"))
        .stdout(predicate::str::contains("run"))
        .stdout(predicate::str::contains("list"))
        .stdout(predicate::str::contains("reset"))
        .stdout(predicate::str::contains("add"))
        .stdout(predicate::str::contains("remove"))
        .stdout(predicate::str::contains("status"))
        .stdout(predicate::str::contains("update"));
}

#[test]
fn help_shows_package_description() {
    let (mut cmd, _dir) = veiled();
    cmd.arg("--help")
        .assert()
        .success()
        .stdout(predicate::str::contains("Time Machine"));
}

#[test]
fn version_displays_cargo_version() {
    let (mut cmd, _dir) = veiled();
    cmd.arg("--version")
        .assert()
        .success()
        .stdout(predicate::str::contains(env!("CARGO_PKG_VERSION")));
}

// -- add command --

#[test]
fn add_nonexistent_path_exits_with_error() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["add", "/nonexistent/path/that/does/not/exist"])
        .assert()
        .failure()
        .stderr(predicate::str::contains("error:"));
}

#[test]
fn add_file_instead_of_directory_exits_with_error() {
    let file = NamedTempFile::new().unwrap();
    let (mut cmd, _dir) = veiled();
    cmd.args(["add", file.path().to_str().unwrap()])
        .assert()
        .failure()
        .stderr(predicate::str::contains("not a directory"));
}

#[test]
fn add_requires_path_argument() {
    let (mut cmd, _dir) = veiled();
    cmd.arg("add").assert().failure();
}

#[test]
fn add_help_shows_path_argument() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["add", "--help"])
        .assert()
        .success()
        .stdout(predicate::str::contains("<PATH>").or(predicate::str::contains("path")));
}

#[test]
fn add_warns_on_nested_path() {
    let parent = TempDir::new().unwrap();
    let child = parent.path().join("nested");
    std::fs::create_dir(&child).unwrap();

    let (mut cmd1, dir) = veiled();
    cmd1.args(["add", parent.path().to_str().unwrap()])
        .assert()
        .success();

    let mut cmd2 = cargo_bin_cmd!("veiled");
    cmd2.env("VEILED_CONFIG_DIR", dir.path());
    cmd2.args(["add", child.to_str().unwrap()])
        .assert()
        .success()
        .stderr(predicate::str::contains("already covered by"));
}

// -- remove command --

#[test]
fn remove_unmanaged_path_shows_not_managed() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["remove", "/nonexistent/path/that/does/not/exist"])
        .assert()
        .failure()
        .stderr(predicate::str::contains("not managed by veiled"));
}

#[test]
fn remove_requires_path_argument() {
    let (mut cmd, _dir) = veiled();
    cmd.arg("remove").assert().failure();
}

#[test]
fn remove_help_shows_path_argument() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["remove", "--help"])
        .assert()
        .success()
        .stdout(predicate::str::contains("<PATH>").or(predicate::str::contains("path")));
}

// -- list command --

#[test]
fn list_exits_successfully() {
    let (mut cmd, _dir) = veiled();
    cmd.arg("list").assert().success();
}

// -- status command --

#[test]
fn status_shows_exclusion_info() {
    let (mut cmd, _dir) = veiled();
    cmd.arg("status").assert().success().stdout(
        predicate::str::contains("excluded by veiled")
            .or(predicate::str::contains("No exclusions")),
    );
}

#[test]
fn status_refresh_flag_accepted() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["status", "--refresh"]).assert().success();
}

#[test]
fn status_help_shows_refresh_flag() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["status", "--help"])
        .assert()
        .success()
        .stdout(predicate::str::contains("--refresh"));
}

// -- reset command --

#[test]
fn reset_aborts_on_decline() {
    let (mut cmd, _dir) = veiled();
    cmd.arg("reset").write_stdin("n\n").assert().success();
}

#[test]
fn reset_help_shows_yes_flag() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["reset", "--help"])
        .assert()
        .success()
        .stdout(predicate::str::contains("--yes"));
}

// -- start command --

#[test]
fn start_help_shows_description() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["start", "--help"])
        .assert()
        .success()
        .stdout(predicate::str::is_empty().not());
}

// -- stop command --

#[test]
fn stop_help_shows_description() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["stop", "--help"])
        .assert()
        .success()
        .stdout(predicate::str::contains("Deactivate daemon"));
}

// -- update command --

#[test]
fn update_help_shows_description() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["update", "--help"])
        .assert()
        .success()
        .stdout(predicate::str::contains(
            "Update binary to the latest version",
        ));
}

#[test]
fn update_displays_current_version() {
    // update will fail (no releases / network) but should print the current version first
    let (mut cmd, _dir) = veiled();
    cmd.arg("update")
        .assert()
        .stdout(predicate::str::contains(env!("CARGO_PKG_VERSION")));
}

// -- verbose flag --

#[test]
fn verbose_flag_accepted_before_subcommand() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["--verbose", "list"]).assert().success();
}

#[test]
fn verbose_flag_accepted_with_status() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["--verbose", "status"]).assert().success();
}

#[test]
fn verbose_flag_shown_in_help() {
    let (mut cmd, _dir) = veiled();
    cmd.arg("--help")
        .assert()
        .success()
        .stdout(predicate::str::contains("--verbose"));
}

#[test]
fn start_help_shows_install_description() {
    let (mut cmd, _dir) = veiled();
    cmd.args(["start", "--help"])
        .assert()
        .success()
        .stdout(predicate::str::contains("Install binary"));
}

// -- unknown command --

#[test]
fn unknown_command_exits_with_error() {
    let (mut cmd, _dir) = veiled();
    cmd.arg("foobar").assert().failure();
}

// -- invalid config --

const INVALID_TOML: &str = "auto_update = false\n{{invalid toml";
const INVALID_JSON: &str = "{{not valid json";

struct Sandbox {
    home: TempDir,
    config_dir: TempDir,
}

impl Sandbox {
    fn new() -> Self {
        Self {
            home: TempDir::new().unwrap(),
            config_dir: TempDir::new().unwrap(),
        }
    }

    fn veiled(&self) -> Command {
        let mut cmd = cargo_bin_cmd!("veiled");
        cmd.env("HOME", self.home.path())
            .env("VEILED_CONFIG_DIR", self.config_dir.path());
        cmd
    }

    fn file(&self, name: &str) -> PathBuf {
        self.config_dir.path().join(name)
    }

    fn files(&self) -> BTreeMap<OsString, Vec<u8>> {
        fs::read_dir(self.config_dir.path())
            .unwrap()
            .map(|entry| entry.unwrap())
            .map(|entry| (entry.file_name(), fs::read(entry.path()).unwrap()))
            .collect()
    }

    /// Creates a directory and registers it as an exclusion with a valid config.
    fn add_exclusion(&self) -> PathBuf {
        let dir = self.home.path().join("excluded");
        fs::create_dir(&dir).unwrap();
        fs::write(self.file("config.toml"), "auto_update = false\n").unwrap();
        self.veiled().arg("add").arg(&dir).assert().success();
        dir
    }
}

fn is_excluded(path: &Path) -> bool {
    xattr::get(path, "com.apple.metadata:com_apple_backup_excludeItem")
        .unwrap()
        .is_some()
}

// -- status diagnostics --

fn status(sandbox: &Sandbox) -> assert_cmd::assert::Assert {
    sandbox.veiled().arg("status").assert().success()
}

#[test]
fn status_reports_a_missing_plist_without_checking_the_daemon() {
    let sandbox = Sandbox::new();

    status(&sandbox)
        .stdout(predicate::str::contains("Plist: not installed"))
        .stdout(predicate::str::contains("Daemon:").not())
        .stdout(predicate::str::contains("Binary:").not())
        .stdout(predicate::str::contains("Config: valid"))
        .stdout(predicate::str::contains("No exclusions"))
        .stderr(predicate::str::is_empty());
}

fn stub_launchctl(dir: &Path) -> PathBuf {
    let stub = dir.join("launchctl");
    fs::write(&stub, "#!/bin/sh\nexit 0\n").unwrap();
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        fs::set_permissions(&stub, fs::Permissions::from_mode(0o755)).unwrap();
    }
    dir.to_path_buf()
}

fn plant_legacy_plist(sandbox: &Sandbox) -> PathBuf {
    let legacy = sandbox
        .home
        .path()
        .join("Library/LaunchAgents/com.veiled.agent.plist");
    fs::create_dir_all(legacy.parent().unwrap()).unwrap();
    fs::write(&legacy, "<plist version=\"1.0\"></plist>\n").unwrap();
    legacy
}

#[test]
fn stop_removes_the_legacy_launchctl_agent_when_nothing_is_registered() {
    let sandbox = Sandbox::new();
    let stub_dir = TempDir::new().unwrap();
    let legacy = plant_legacy_plist(&sandbox);

    sandbox
        .veiled()
        .env("PATH", stub_launchctl(stub_dir.path()))
        .arg("stop")
        .assert()
        .success()
        .stdout(predicate::str::contains("Daemon is not running."));

    assert!(!legacy.exists());
}

#[test]
fn start_removes_the_legacy_launchctl_agent_before_its_own_registration() {
    let sandbox = Sandbox::new();
    let stub_dir = TempDir::new().unwrap();
    let legacy = plant_legacy_plist(&sandbox);

    // No bundle carries the plist here, so the registration itself fails; the legacy
    // job must still be gone so it never schedules alongside a later registration.
    sandbox
        .veiled()
        .env("PATH", stub_launchctl(stub_dir.path()))
        .arg("start")
        .assert()
        .failure();

    assert!(!legacy.exists());
}

#[test]
fn run_warns_when_the_pinned_disk_access_is_missing() {
    let sandbox = Sandbox::new();
    fs::write(sandbox.file("config.toml"), "auto_update = false\n").unwrap();

    sandbox
        .veiled()
        .env("VEILED_DISK_ACCESS", "missing")
        .args(["run", "--dry-run"])
        .assert()
        .success()
        .stderr(predicate::str::contains(
            "warning: full disk access is missing",
        ));
}

#[test]
fn status_reports_an_invalid_config_without_changes() {
    for (name, content) in [("config.toml", INVALID_TOML), ("config.json", INVALID_JSON)] {
        let sandbox = Sandbox::new();
        fs::write(sandbox.file(name), content).unwrap();

        status(&sandbox)
            .stdout(predicate::str::contains("Config: invalid"))
            .stdout(predicate::str::contains(name));

        assert_eq!(fs::read_to_string(sandbox.file(name)).unwrap(), content);
    }
}

#[test]
fn status_does_not_create_or_migrate_the_config() {
    let sandbox = Sandbox::new();
    status(&sandbox).stdout(predicate::str::contains("Config: valid"));
    assert!(!sandbox.file("config.toml").exists());

    let legacy = r#"{"searchPaths": ["~/Code"]}"#;
    fs::write(sandbox.file("config.json"), legacy).unwrap();

    status(&sandbox).stdout(predicate::str::contains("Config: valid"));

    assert!(!sandbox.file("config.toml").exists());
    assert_eq!(
        fs::read_to_string(sandbox.file("config.json")).unwrap(),
        legacy
    );
}

// -- run: per-path failures --

/// A home and config directory whose scan finds `x/node_modules` and `y/node_modules`,
/// with `x/node_modules` read-only so its exclusion attribute cannot be written.
#[cfg(target_os = "macos")]
struct PartialFailure {
    home: TempDir,
    config: TempDir,
}

#[cfg(target_os = "macos")]
impl PartialFailure {
    fn new() -> Self {
        let home = TempDir::new().unwrap();
        let config = TempDir::new().unwrap();
        let fixture = Self { home, config };
        std::fs::create_dir_all(fixture.failing()).unwrap();
        std::fs::create_dir_all(fixture.working()).unwrap();
        std::fs::write(
            fixture.config.path().join("config.toml"),
            format!(
                "search_paths = [\"{}\"]\nignore_paths = []\nauto_update = false\n",
                fixture.home.path().display()
            ),
        )
        .unwrap();
        fixture.set_failing_mode(0o555);
        fixture
    }

    fn failing(&self) -> std::path::PathBuf {
        self.home.path().join("x/node_modules")
    }

    fn working(&self) -> std::path::PathBuf {
        self.home.path().join("y/node_modules")
    }

    fn set_failing_mode(&self, mode: u32) {
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(self.failing(), std::fs::Permissions::from_mode(mode)).unwrap();
    }

    fn run(&self) -> assert_cmd::assert::Assert {
        cargo_bin_cmd!("veiled")
            .env("HOME", self.home.path())
            .env("VEILED_CONFIG_DIR", self.config.path())
            .arg("run")
            .assert()
    }

    fn registered(&self, path: &std::path::Path) -> bool {
        let registry = std::fs::read_to_string(self.config.path().join("registry.json"));
        registry.is_ok_and(|r| r.contains(&format!("\"{}\"", path.display())))
    }
}

#[cfg(target_os = "macos")]
fn has_exclusion(path: &std::path::Path) -> bool {
    xattr::get(path, "com.apple.metadata:com_apple_backup_excludeItem")
        .unwrap()
        .is_some()
}

fn commands_that_change_state(target: &Path) -> Vec<Vec<OsString>> {
    vec![
        vec!["run".into()],
        vec!["run".into(), "--dry-run".into()],
        vec!["add".into(), target.into()],
        vec!["remove".into(), target.into()],
        vec!["reset".into(), "--yes".into()],
    ]
}

fn assert_rejects_invalid_config(sandbox: &Sandbox, args: &[OsString], file: &str) {
    let before = sandbox.files();

    sandbox
        .veiled()
        .args(args)
        .assert()
        .failure()
        .stderr(predicate::str::contains("error:"))
        .stderr(predicate::str::contains(file));

    assert_eq!(sandbox.files(), before, "{args:?} changed a file");
}

#[test]
fn invalid_config_toml_stops_commands_without_changes() {
    let sandbox = Sandbox::new();
    let dir = sandbox.add_exclusion();
    let other = sandbox.home.path().join("other");
    fs::create_dir(&other).unwrap();
    fs::write(sandbox.file("config.toml"), INVALID_TOML).unwrap();

    for args in commands_that_change_state(&dir) {
        assert_rejects_invalid_config(&sandbox, &args, "config.toml");
        assert!(is_excluded(&dir), "{args:?} removed the exclusion");
    }
    assert_rejects_invalid_config(&sandbox, &["add".into(), (&other).into()], "config.toml");
    assert!(!is_excluded(&other));
}

#[test]
fn invalid_legacy_config_json_stops_commands_without_changes() {
    let sandbox = Sandbox::new();
    let dir = sandbox.add_exclusion();
    fs::remove_file(sandbox.file("config.toml")).unwrap();
    fs::write(sandbox.file("config.json"), INVALID_JSON).unwrap();

    for args in commands_that_change_state(&dir) {
        assert_rejects_invalid_config(&sandbox, &args, "config.json");
        assert!(is_excluded(&dir), "{args:?} removed the exclusion");
    }
}

#[test]
fn invalid_config_stops_reset_with_nothing_to_remove() {
    let sandbox = Sandbox::new();
    fs::write(sandbox.file("config.toml"), INVALID_TOML).unwrap();

    assert_rejects_invalid_config(&sandbox, &["reset".into()], "config.toml");
}

#[test]
fn empty_config_is_not_invalid() {
    for name in ["config.toml", "config.json"] {
        let sandbox = Sandbox::new();
        fs::write(sandbox.file(name), "").unwrap();
        let dir = sandbox.home.path().join("excluded");
        fs::create_dir(&dir).unwrap();

        sandbox.veiled().arg("add").arg(&dir).assert().success();

        let saved = fs::read_to_string(sandbox.file("config.toml")).unwrap();
        // An existing TOML stays without the key, so the next `run` still migrates it.
        // An empty JSON leaves no TOML behind, so a new config is created.
        let expected = (name == "config.json").then_some("search_paths = [\"~\"]");
        assert_eq!(
            saved.lines().find(|line| line.starts_with("search_paths")),
            expected,
            "{name}: {saved}"
        );
        assert!(saved.contains("auto_update = true"), "{name}: {saved}");
    }
}

#[test]
#[cfg(target_os = "macos")]
fn run_registers_the_paths_that_work_when_one_fails() {
    let fixture = PartialFailure::new();
    let failing = fixture.failing();

    fixture
        .run()
        .success()
        .stdout(predicate::str::contains("1 new path"))
        .stderr(predicate::str::contains("warning:"))
        .stderr(predicate::str::contains(failing.to_str().unwrap()));

    assert!(fixture.registered(&fixture.working()));
    assert!(has_exclusion(&fixture.working()));
    assert!(!fixture.registered(&failing));

    fixture.set_failing_mode(0o755);
    fixture.run().success();

    assert!(fixture.registered(&failing));
    assert!(has_exclusion(&failing));
}

#[test]
#[cfg(target_os = "macos")]
fn run_counts_the_re_applied_exclusions_that_work_when_one_fails() {
    let fixture = PartialFailure::new();
    let failing = fixture.failing();
    std::fs::write(
        fixture.config.path().join("registry.json"),
        format!(
            r#"{{"paths": ["{}", "{}"]}}"#,
            failing.display(),
            fixture.working().display()
        ),
    )
    .unwrap();

    fixture
        .run()
        .success()
        .stdout(predicate::str::contains("Re-applied: 1 lost exclusion"))
        .stderr(predicate::str::contains("warning:"))
        .stderr(predicate::str::contains(failing.to_str().unwrap()));

    assert!(has_exclusion(&fixture.working()));
    assert!(fixture.registered(&failing));

    fixture.set_failing_mode(0o755);
    fixture
        .run()
        .success()
        .stdout(predicate::str::contains("Re-applied: 1 lost exclusion"));

    assert!(has_exclusion(&failing));
}

// -- sibling file check --

fn home_with(files: &[&str], dirs: &[&str]) -> (TempDir, TempDir) {
    let home = TempDir::new().unwrap();
    let config = TempDir::new().unwrap();
    std::fs::write(
        config.path().join("config.toml"),
        "search_paths = [\"~\"]\nauto_update = false\n",
    )
    .unwrap();
    for dir in dirs {
        std::fs::create_dir_all(home.path().join(dir)).unwrap();
    }
    for file in files {
        let path = home.path().join(file);
        std::fs::create_dir_all(path.parent().unwrap()).unwrap();
        std::fs::write(path, "").unwrap();
    }
    (home, config)
}

fn veiled_in(home: &TempDir, config: &TempDir, args: &[&str]) -> std::process::Output {
    let output = cargo_bin_cmd!("veiled")
        .env("HOME", home.path())
        .env("VEILED_CONFIG_DIR", config.path())
        .args(args)
        .output()
        .unwrap();
    assert!(output.status.success(), "{output:?}");
    output
}

fn excluded(home: &TempDir, config: &TempDir) -> Vec<String> {
    let output = veiled_in(home, config, &["list"]);
    let prefix = format!("{}/", home.path().display());
    let mut paths: Vec<String> = String::from_utf8_lossy(&output.stdout)
        .lines()
        .filter_map(|line| line.trim().split_once(&prefix))
        .map(|(_, rest)| rest.to_string())
        .collect();
    paths.sort();
    paths
}

#[test]
fn run_excludes_a_generic_name_only_next_to_its_sibling() {
    let (home, config) = home_with(&["a/Cargo.toml"], &["a/target", "b/target"]);

    veiled_in(&home, &config, &["run"]);

    assert_eq!(excluded(&home, &config), ["a/target"]);
}

#[test]
fn run_excludes_names_decided_alone_but_not_tmp() {
    let names = [
        "node_modules",
        ".next",
        ".nuxt",
        ".turbo",
        ".cache",
        ".vite",
        ".vercel",
        ".output",
        ".parcel-cache",
        ".nyc_output",
        ".venv",
        "__pycache__",
        ".mypy_cache",
        ".pytest_cache",
        ".gradle",
        "Pods",
        ".build",
        ".idea",
    ];
    let mut dirs: Vec<String> = names.iter().map(|name| format!("p/{name}")).collect();
    dirs.extend(["p/tmp".to_string(), "p/.tmp".to_string()]);
    let dirs: Vec<&str> = dirs.iter().map(String::as_str).collect();
    let (home, config) = home_with(&[], &dirs);

    veiled_in(&home, &config, &["run"]);

    let mut expected: Vec<String> = names.iter().map(|name| format!("p/{name}")).collect();
    expected.sort();
    assert_eq!(excluded(&home, &config), expected);
}

#[test]
fn run_confirms_every_generic_name_by_each_accepted_sibling() {
    let table: &[(&[&str], &[&str])] = &[
        (&["dist"], &["setup.py", "package.json"]),
        (
            &["build"],
            &[
                "pubspec.yaml",
                "build.gradle",
                "build.gradle.kts",
                "setup.py",
            ],
        ),
        (&["out", "coverage"], &["package.json"]),
        (&["vendor"], &["go.mod", "composer.json", "Gemfile"]),
        (
            &["target"],
            &[
                "deps.edn",
                "project.clj",
                "pom.xml",
                "Cargo.toml",
                "build.sbt",
                "plugins.sbt",
            ],
        ),
        (&["venv"], &["pyproject.toml", "requirements.txt"]),
        (&["bin", "obj"], &["App.csproj", "App.fsproj"]),
        (&[".cpcache"], &["deps.edn"]),
        (&[".shadow-cljs"], &["shadow-cljs.edn"]),
        (&[".dart_tool", ".packages"], &["pubspec.yaml"]),
        (&["_build"], &["mix.exs", "dune-project"]),
        (&["deps"], &["mix.exs"]),
        (&["elm-stuff"], &["elm.json"]),
        (&[".godot"], &["project.godot"]),
        (&[".stack-work"], &["stack.yaml"]),
        (&[".angular"], &["angular.json"]),
        (&[".svelte-kit"], &["svelte.config.js"]),
        (&[".yarn"], &[".yarnrc.yml"]),
        (&["bower_components"], &["bower.json"]),
        (&["cache"], &["workspace.yml"]),
        (&[".nox"], &["noxfile.py"]),
        (&[".tox"], &["tox.ini"]),
        (&["__pypackages__"], &["pyproject.toml"]),
        (&["renv"], &["renv.lock"]),
        (&["Carthage"], &["Cartfile"]),
        (&["DerivedData"], &["App.xcodeproj"]),
        (&[".terraform"], &[".terraform.lock.hcl"]),
        (&[".terraform.d"], &[".terraformrc"]),
        (&[".terragrunt-cache"], &["terragrunt.hcl"]),
        (&["cdk.out"], &["cdk.json"]),
        (&[".direnv"], &[".envrc"]),
        (&[".vagrant"], &["Vagrantfile"]),
        (&[".zig-cache", "zig-out"], &["build.zig"]),
    ];
    let mut files = Vec::new();
    let mut confirmed = Vec::new();
    let mut refused = Vec::new();
    for (names, siblings) in table {
        for name in *names {
            for sibling in *siblings {
                let project = format!("p/{name}-{sibling}");
                files.push(format!("{project}/{sibling}"));
                confirmed.push(format!("{project}/{name}"));
            }
            refused.push(format!("p/alone-{name}/{name}"));
        }
    }
    let files: Vec<&str> = files.iter().map(String::as_str).collect();
    let dirs: Vec<&str> = confirmed
        .iter()
        .chain(&refused)
        .map(String::as_str)
        .collect();
    let (home, config) = home_with(&files, &dirs);

    veiled_in(&home, &config, &["run"]);

    confirmed.sort();
    assert_eq!(excluded(&home, &config), confirmed);
}

#[test]
fn run_accepts_a_directory_as_sibling() {
    let (home, config) = home_with(&[], &["ios/App.xcodeproj", "ios/DerivedData"]);

    veiled_in(&home, &config, &["run"]);

    assert_eq!(excluded(&home, &config), ["ios/DerivedData"]);
}

#[test]
fn run_finds_name_only_artifacts_inside_a_refused_folder() {
    let (home, config) = home_with(&[], &["p/vendor/lib/node_modules"]);

    veiled_in(&home, &config, &["run"]);

    assert_eq!(excluded(&home, &config), ["p/vendor/lib/node_modules"]);
}

#[test]
fn run_checks_siblings_in_repositories_except_for_git_ignored_folders() {
    let (home, config) = home_with(
        &["repo/build/notes", "repo/vendor/node_modules/pkg"],
        &["repo/dist"],
    );
    let repo = home.path().join("repo");
    std::process::Command::new("git")
        .arg("init")
        .arg(&repo)
        .output()
        .unwrap();
    std::fs::write(repo.join(".gitignore"), "vendor/\n").unwrap();
    std::fs::write(repo.join("dist/bundle"), "").unwrap();

    let output = veiled_in(&home, &config, &["--verbose", "run"]);

    assert_eq!(excluded(&home, &config), ["repo/vendor"]);
    let stderr = String::from_utf8_lossy(&output.stderr);
    assert!(!stderr.contains("repo/vendor"), "{stderr}");
}

#[test]
fn verbose_run_reports_each_refused_folder_with_expected_siblings() {
    let (home, config) = home_with(&[], &["b/target"]);

    let output = veiled_in(&home, &config, &["--verbose", "run"]);

    let stderr = String::from_utf8_lossy(&output.stderr);
    let line = stderr
        .lines()
        .find(|line| line.contains("b/target"))
        .unwrap_or_else(|| panic!("no refusal line: {stderr}"));
    assert!(line.contains("deps.edn"), "{line}");
    assert!(line.contains("Cargo.toml"), "{line}");
}

// -- home folder protections --

/// Creates `dirs` inside a temporary home folder, runs a scan with `config`,
/// and returns the excluded paths relative to that home folder.
fn excluded_in_home(config: &str, dirs: &[&str], setup: impl Fn(&Path)) -> Vec<String> {
    let home = TempDir::new().unwrap();
    let config_dir = TempDir::new().unwrap();
    for dir in dirs {
        std::fs::create_dir_all(home.path().join(dir)).unwrap();
    }
    setup(home.path());
    std::fs::write(
        config_dir.path().join("config.toml"),
        format!("ignore_paths = []\nauto_update = false\n{config}"),
    )
    .unwrap();

    let veiled = |arg: &str| {
        let mut cmd = cargo_bin_cmd!("veiled");
        cmd.env("HOME", home.path())
            .env("VEILED_CONFIG_DIR", config_dir.path())
            .env_remove("XDG_CONFIG_HOME")
            .arg(arg);
        cmd.assert().success().get_output().stdout.clone()
    };

    veiled("run");
    let listed = String::from_utf8(veiled("list")).unwrap();
    let prefix = format!("{}/", home.path().display());
    let mut excluded: Vec<String> = listed
        .lines()
        .filter_map(|line| line.trim().strip_prefix(&prefix))
        .map(str::to_string)
        .collect();
    excluded.sort();
    excluded
}

#[test]
fn run_skips_hidden_directories_directly_under_home() {
    let excluded = excluded_in_home(
        "search_paths = [\"~\"]\n",
        &[
            ".nvm/versions/node_modules",
            ".vscode/extensions/dist",
            ".cache",
            "project/node_modules",
            "project/.venv",
            "project/.config/node_modules",
        ],
        |_| {},
    );

    assert_eq!(
        excluded,
        [
            "project/.config/node_modules",
            "project/.venv",
            "project/node_modules"
        ]
    );
}

#[test]
fn run_processes_hidden_directory_listed_in_search_paths() {
    let excluded = excluded_in_home(
        "search_paths = [\"~\", \"~/.tools\", \"~/.config/code\"]\n",
        &[
            ".tools/app/node_modules",
            ".config/code/app/node_modules",
            ".nvm/node_modules",
        ],
        |_| {},
    );

    assert_eq!(
        excluded,
        [".config/code/app/node_modules", ".tools/app/node_modules"]
    );
}

#[test]
fn run_excludes_extra_exclusion_inside_hidden_directory() {
    let excluded = excluded_in_home(
        "search_paths = [\"~\"]\nextra_exclusions = [\"~/.nvm/versions\"]\n",
        &[".nvm/versions"],
        |_| {},
    );

    assert_eq!(excluded, [".nvm/versions"]);
}

fn git_repo_with_ignored(repo: &Path, ignored: &str) {
    std::process::Command::new("git")
        .arg("init")
        .arg(repo)
        .output()
        .unwrap();
    std::fs::write(repo.join(".gitignore"), ignored).unwrap();
}

#[test]
fn run_ignores_gitignore_of_home_repository_only() {
    let excluded = excluded_in_home(
        "search_paths = [\"~\"]\n",
        &["Documents/taxes", "node_modules", "project/generated"],
        |home| {
            git_repo_with_ignored(home, "Documents/\n");
            git_repo_with_ignored(&home.join("project"), "generated/\n");
            std::fs::write(home.join("Documents/taxes/2025.txt"), "data").unwrap();
            std::fs::write(home.join("project/generated/out.txt"), "data").unwrap();
        },
    );

    assert_eq!(excluded, ["node_modules", "project/generated"]);
}

// -- worktrees and submodules --

// git exports these to hooks, which would point the fixtures at the real repository
const GIT_HOOK_VARS: [&str; 3] = ["GIT_DIR", "GIT_INDEX_FILE", "GIT_WORK_TREE"];

fn git(repo: &Path, args: &[&str]) {
    let mut cmd = std::process::Command::new("git");
    for var in GIT_HOOK_VARS {
        cmd.env_remove(var);
    }
    let status = cmd
        .arg("-C")
        .arg(repo)
        .args(["-c", "user.name=test", "-c", "user.email=test@test"])
        .args([
            "-c",
            "commit.gpgsign=false",
            "-c",
            "core.hooksPath=/dev/null",
        ])
        .args(["-c", "protocol.file.allow=always"])
        .args(args)
        .status()
        .unwrap();
    assert!(status.success(), "git {args:?} failed");
}

fn init_repo(path: &Path) {
    std::fs::create_dir(path).unwrap();
    git(path, &["init", "--quiet"]);
    git(path, &["commit", "--quiet", "--allow-empty", "-m", "init"]);
}

fn ignore_folder(repo: &Path) -> PathBuf {
    std::fs::write(repo.join(".gitignore"), "generated/\n").unwrap();
    let ignored = repo.join("generated");
    std::fs::create_dir(&ignored).unwrap();
    std::fs::write(ignored.join("output"), "data").unwrap();
    ignored
}

fn assert_run_excludes(search_path: &Path, expected: &Path) {
    let home = TempDir::new().unwrap();
    let (mut run, config_dir) = veiled();
    std::fs::write(
        config_dir.path().join("config.toml"),
        format!(
            "search_paths = ['{}']\nauto_update = false\n",
            search_path.display()
        ),
    )
    .unwrap();
    for var in GIT_HOOK_VARS {
        run.env_remove(var);
    }
    run.env("HOME", home.path()).arg("run").assert().success();

    let mut list = cargo_bin_cmd!("veiled");
    list.env("VEILED_CONFIG_DIR", config_dir.path())
        .env("HOME", home.path())
        .arg("list")
        .assert()
        .success()
        .stdout(predicate::str::contains(expected.to_str().unwrap()));
}

#[test]
fn run_excludes_ignored_folder_in_worktree() {
    let root = TempDir::new().unwrap();
    let main = root.path().join("main");
    let worktree = root.path().join("worktree");
    init_repo(&main);
    git(
        &main,
        &["worktree", "add", "--quiet", worktree.to_str().unwrap()],
    );
    let ignored = ignore_folder(&worktree);

    assert_run_excludes(&worktree, &ignored);
}

#[test]
fn run_excludes_ignored_folder_in_submodule() {
    let root = TempDir::new().unwrap();
    let library = root.path().join("library");
    let superproject = root.path().join("superproject");
    init_repo(&library);
    init_repo(&superproject);
    git(
        &superproject,
        &[
            "submodule",
            "add",
            "--quiet",
            library.to_str().unwrap(),
            "sub",
        ],
    );
    let ignored = ignore_folder(&superproject.join("sub"));

    assert_run_excludes(&superproject, &ignored);
}

// -- custom rules --

fn home_with_rules(rules: &str, files: &[&str], dirs: &[&str]) -> (TempDir, TempDir) {
    let (home, config) = home_with(files, dirs);
    std::fs::write(
        config.path().join("config.toml"),
        format!("search_paths = [\"~\"]\nauto_update = false\n{rules}"),
    )
    .unwrap();
    (home, config)
}

#[test]
fn run_excludes_a_custom_name_next_to_its_sibling() {
    let (home, config) = home_with_rules(
        "[[rules]]\nname = \"generated\"\nsiblings = [\"schema.graphql\"]\n",
        &["a/schema.graphql"],
        &["a/generated", "b/generated"],
    );

    veiled_in(&home, &config, &["run"]);

    assert_eq!(excluded(&home, &config), ["a/generated"]);
}

#[test]
fn run_excludes_by_name_a_custom_rule_without_siblings() {
    for siblings in ["", "siblings = []\n"] {
        let (home, config) = home_with_rules(
            &format!("[[rules]]\nname = \"generated\"\n{siblings}"),
            &[],
            &["a/generated"],
        );

        veiled_in(&home, &config, &["run"]);

        assert_eq!(excluded(&home, &config), ["a/generated"], "{siblings:?}");
    }
}

#[test]
fn run_confirms_a_custom_name_by_any_sibling_of_its_repeated_rules() {
    let (home, config) = home_with_rules(
        "[[rules]]\nname = \"generated\"\nsiblings = [\"*.graphql\", \"codegen.yml\"]\n\
         [[rules]]\nname = \"generated\"\nsiblings = [\"buf.yaml\"]\n",
        &["a/schema.graphql", "b/codegen.yml", "c/buf.yaml"],
        &["a/generated", "b/generated", "c/generated", "d/generated"],
    );

    veiled_in(&home, &config, &["run"]);

    assert_eq!(
        excluded(&home, &config),
        ["a/generated", "b/generated", "c/generated"]
    );
}

#[test]
fn run_decides_by_name_when_one_repeated_rule_has_no_siblings() {
    let (home, config) = home_with_rules(
        "[[rules]]\nname = \"generated\"\nsiblings = [\"buf.yaml\"]\n\
         [[rules]]\nname = \"generated\"\n",
        &[],
        &["a/generated"],
    );

    veiled_in(&home, &config, &["run"]);

    assert_eq!(excluded(&home, &config), ["a/generated"]);
}

#[test]
fn run_accepts_tmp_names_in_custom_rules() {
    let (home, config) = home_with_rules(
        "[[rules]]\nname = \"tmp\"\n[[rules]]\nname = \".tmp\"\n",
        &[],
        &["a/tmp", "a/.tmp"],
    );

    veiled_in(&home, &config, &["run"]);

    assert_eq!(excluded(&home, &config), ["a/.tmp", "a/tmp"]);
}

#[test]
fn invalid_custom_rule_stops_commands_without_changes() {
    let invalid = [
        "[[rules]]\nsiblings = []\n",
        "[[rules]]\nname = \"\"\n",
        "[[rules]]\nname = \"a/b\"\n",
        "[[rules]]\nname = 1\n",
        "[[rules]]\nname = \"gen\"\nsiblings = \"buf.yaml\"\n",
        "[[rules]]\nname = \"gen\"\nsibling = [\"buf.yaml\"]\n",
        "[[rules]]\nname = \"node_modules\"\n",
        "rules = \"gen\"\n",
    ];
    let sandbox = Sandbox::new();
    let dir = sandbox.add_exclusion();

    for rules in invalid {
        fs::write(sandbox.file("config.toml"), rules).unwrap();
        for args in commands_that_change_state(&dir) {
            assert_rejects_invalid_config(&sandbox, &args, "config.toml");
            assert!(is_excluded(&dir), "{args:?} removed the exclusion");
        }
    }
}

#[test]
fn add_remove_and_reset_keep_the_custom_rules() {
    let sandbox = Sandbox::new();
    let first = sandbox.home.path().join("first");
    let second = sandbox.home.path().join("second");
    fs::create_dir(&first).unwrap();
    fs::create_dir(&second).unwrap();
    fs::write(
        sandbox.file("config.toml"),
        "auto_update = false\n[[rules]]\nname = \"generated\"\nsiblings = [\"buf.yaml\"]\n",
    )
    .unwrap();
    let assert_rules_kept = |command: &str| {
        let saved = fs::read_to_string(sandbox.file("config.toml")).unwrap();
        assert!(
            saved.contains("[[rules]]\nname = \"generated\"\nsiblings = [\"buf.yaml\"]"),
            "{command}: {saved}"
        );
    };

    sandbox.veiled().arg("add").arg(&first).assert().success();
    sandbox.veiled().arg("add").arg(&second).assert().success();
    assert_rules_kept("add");
    sandbox
        .veiled()
        .arg("remove")
        .arg(&first)
        .assert()
        .success();
    assert_rules_kept("remove");
    sandbox.veiled().args(["reset", "--yes"]).assert().success();
    assert_rules_kept("reset");
}

// -- default scope and migration --

const OLD_DEFAULT: &str = "search_paths = [\"~/Projects\", \"~/Developer\"]\nauto_update = false\n";

fn sandbox_with(config: &str) -> Sandbox {
    let sandbox = Sandbox::new();
    fs::write(sandbox.file("config.toml"), config).unwrap();
    sandbox
}

fn saved_config(sandbox: &Sandbox) -> String {
    fs::read_to_string(sandbox.file("config.toml")).unwrap()
}

fn run_and_parse(sandbox: &Sandbox) -> toml::Table {
    sandbox.veiled().arg("run").assert().success();
    toml::from_str(&saved_config(sandbox)).unwrap()
}

fn strings(table: &toml::Table, key: &str) -> Vec<String> {
    table[key]
        .as_array()
        .unwrap()
        .iter()
        .map(|item| item.as_str().unwrap().to_string())
        .collect()
}

fn assert_migrated_to_home(table: &toml::Table) {
    assert_eq!(strings(table, "search_paths"), ["~"]);
    assert_eq!(table["config_version"].as_integer(), Some(2));
}

const NEW_IGNORE_PATHS: [&str; 6] = [
    "~/.Trash",
    "~/Library",
    "~/Downloads",
    "~/Music",
    "~/Movies",
    "~/Pictures",
];

#[test]
fn new_config_scans_the_home_folder() {
    for command in ["run", "add"] {
        let sandbox = Sandbox::new();
        // A recent check keeps the default `auto_update` from reaching the network.
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_secs();
        fs::write(
            sandbox.file("registry.json"),
            format!(r#"{{"paths": [], "last_update_check": {now}}}"#),
        )
        .unwrap();
        let mut cmd = sandbox.veiled();
        cmd.arg(command);
        if command == "add" {
            let dir = sandbox.home.path().join("excluded");
            fs::create_dir(&dir).unwrap();
            cmd.arg(dir);
        }
        cmd.assert().success();

        let table: toml::Table = toml::from_str(&saved_config(&sandbox)).unwrap();
        assert_migrated_to_home(&table);
        assert_eq!(strings(&table, "ignore_paths"), NEW_IGNORE_PATHS);
    }
}

#[test]
fn run_migrates_the_old_default_in_any_order_and_spelling() {
    let sandbox = Sandbox::new();
    let home = sandbox.home.path().display().to_string();
    let lists = [
        "[\"~/Projects\", \"~/Developer\"]".to_string(),
        "[\"~/Developer\", \"~/Projects\"]".to_string(),
        format!("['{home}/Developer', '{home}/Projects']"),
    ];
    for list in lists {
        fs::write(
            sandbox.file("config.toml"),
            format!("search_paths = {list}\nauto_update = false\n"),
        )
        .unwrap();

        let table = run_and_parse(&sandbox);

        assert_migrated_to_home(&table);
        assert!(!table.contains_key("ignore_paths"), "{list}: {table}");
    }
}

#[test]
fn migration_adds_media_folders_to_ignore_paths_without_duplicates() {
    let sandbox = Sandbox::new();
    let music = sandbox.home.path().join("Music");
    fs::write(
        sandbox.file("config.toml"),
        format!(
            "{OLD_DEFAULT}ignore_paths = [\"~/Library\", '{}']\n",
            music.display()
        ),
    )
    .unwrap();

    let table = run_and_parse(&sandbox);

    assert_eq!(
        strings(&table, "ignore_paths"),
        [
            "~/Library",
            music.to_str().unwrap(),
            "~/Movies",
            "~/Pictures"
        ]
    );
}

#[test]
fn migration_keeps_a_folder_linked_outside_the_home_folder() {
    let outside = TempDir::new().unwrap();
    for config in [OLD_DEFAULT, "auto_update = false\n"] {
        let sandbox = sandbox_with(config);
        std::os::unix::fs::symlink(outside.path(), sandbox.home.path().join("Developer")).unwrap();
        fs::create_dir(sandbox.home.path().join("code")).unwrap();
        std::os::unix::fs::symlink(
            sandbox.home.path().join("code"),
            sandbox.home.path().join("Projects"),
        )
        .unwrap();

        let table = run_and_parse(&sandbox);

        assert_eq!(strings(&table, "search_paths"), ["~", "~/Developer"]);
    }
}

#[test]
fn migration_of_a_missing_search_paths_key_extends_own_ignore_paths() {
    let sandbox = sandbox_with("ignore_paths = []\nauto_update = false\n");

    let table = run_and_parse(&sandbox);

    assert!(!table.contains_key("search_paths"), "{table}");
    assert_eq!(table["config_version"].as_integer(), Some(2));
    assert_eq!(
        strings(&table, "ignore_paths"),
        ["~/Music", "~/Movies", "~/Pictures"]
    );
}

#[test]
fn migration_only_marks_any_other_scope() {
    for list in [
        "[]",
        "[\"~/Projects\"]",
        "[\"~/Projects\", \"~/Developer\", \"~/Code\"]",
    ] {
        let config = format!("search_paths = {list}\nignore_paths = []\nauto_update = false\n");
        let sandbox = sandbox_with(&config);

        run_and_parse(&sandbox);

        assert_eq!(
            saved_config(&sandbox),
            format!("{config}config_version = 2\n")
        );
    }
}

#[test]
fn marked_config_does_not_migrate_again() {
    for version in ["0", "1", "2", "7", "-1"] {
        let config = format!("{OLD_DEFAULT}config_version = {version}\n");
        let sandbox = sandbox_with(&config);

        sandbox.veiled().arg("run").assert().success();

        assert_eq!(saved_config(&sandbox), config);
    }
}

#[test]
fn marker_of_another_type_makes_the_config_invalid() {
    for version in ["\"2\"", "2.0", "true"] {
        let sandbox = sandbox_with(&format!("{OLD_DEFAULT}config_version = {version}\n"));

        assert_rejects_invalid_config(&sandbox, &["run".into()], "config.toml");
    }
}

#[test]
fn only_run_migrates_and_other_commands_keep_the_marker_as_it_is() {
    for marker in [None, Some(7)] {
        let line = marker.map_or(String::new(), |v| format!("config_version = {v}\n"));
        let sandbox = sandbox_with(&format!("{OLD_DEFAULT}{line}"));
        let dir = sandbox.home.path().join("excluded");
        let other = sandbox.home.path().join("other");
        fs::create_dir(&dir).unwrap();
        fs::create_dir(&other).unwrap();
        let commands: [Vec<OsString>; 6] = [
            vec!["add".into(), (&dir).into()],
            vec!["add".into(), (&other).into()],
            vec!["list".into()],
            vec!["status".into()],
            vec!["remove".into(), (&dir).into()],
            vec!["reset".into(), "--yes".into()],
        ];

        for args in commands {
            sandbox.veiled().args(&args).assert().success();

            let table: toml::Table = toml::from_str(&saved_config(&sandbox)).unwrap();
            assert_eq!(
                table
                    .get("config_version")
                    .and_then(toml::Value::as_integer),
                marker,
                "{args:?}"
            );
            assert_eq!(strings(&table, "search_paths").len(), 2, "{args:?}");
        }
    }
}

#[test]
fn migration_preserves_comments_and_unknown_keys_without_announcing_itself() {
    let sandbox = sandbox_with(
        r#"# header
search_paths = [ # opening
    # about projects
    "~/Projects", # after projects
    "~/Developer" # after developer
] # after scope
ignore_paths = [
    "~/Library", # after library
]
mystery = { keep = 1 } # unknown
auto_update = false

[unknown_table]
# inside table
key = "value"
"#,
    );

    sandbox
        .veiled()
        .arg("run")
        .assert()
        .success()
        .stdout("Nothing new to exclude.\n")
        .stderr(predicate::str::contains("migrat").not());

    let saved = saved_config(&sandbox);
    for kept in [
        "# header",
        "# opening",
        "# about projects",
        "# after projects",
        "# after developer",
        "# after scope",
        "# after library",
        "mystery = { keep = 1 } # unknown",
        "auto_update = false",
        "[unknown_table]\n# inside table\nkey = \"value\"",
    ] {
        assert!(saved.contains(kept), "lost {kept:?}: {saved}");
    }
    assert_migrated_to_home(&toml::from_str(&saved).unwrap());
}

#[test]
fn run_does_not_scan_when_the_migration_cannot_be_written() {
    use std::os::unix::fs::PermissionsExt;
    let sandbox = sandbox_with(OLD_DEFAULT);
    let artifact = sandbox.home.path().join("Projects/app/node_modules");
    fs::create_dir_all(&artifact).unwrap();
    fs::set_permissions(
        sandbox.file("config.toml"),
        fs::Permissions::from_mode(0o444),
    )
    .unwrap();
    let before = sandbox.files();

    sandbox
        .veiled()
        .arg("run")
        .assert()
        .failure()
        .stderr(predicate::str::contains("config.toml"));

    assert_eq!(sandbox.files(), before);
    assert!(!is_excluded(&artifact));
}

#[test]
fn legacy_json_is_converted_and_then_migrates() {
    for json in [
        r#"{"searchPaths": ["~/Developer", "~/Projects"], "ignorePaths": ["~/Library"], "autoUpdate": false}"#,
        r#"{"ignorePaths": ["~/Library"], "autoUpdate": false}"#,
    ] {
        let sandbox = Sandbox::new();
        fs::write(sandbox.file("config.json"), json).unwrap();

        let table = run_and_parse(&sandbox);

        assert_eq!(table["config_version"].as_integer(), Some(2), "{json}");
        if let Some(paths) = table.get("search_paths") {
            assert_eq!(paths.as_array().unwrap().len(), 1, "{json}");
        }
        assert_eq!(
            strings(&table, "ignore_paths"),
            ["~/Library", "~/Music", "~/Movies", "~/Pictures"]
        );
        assert!(!sandbox.file("config.json").exists());
    }
}

#[test]
fn migration_still_applies_after_add_saves_a_config_without_search_paths() {
    let sandbox = sandbox_with("ignore_paths = []\nauto_update = false\n");
    let dir = sandbox.home.path().join("excluded");
    fs::create_dir(&dir).unwrap();

    sandbox.veiled().arg("add").arg(&dir).assert().success();
    let table = run_and_parse(&sandbox);

    assert_eq!(
        strings(&table, "ignore_paths"),
        ["~/Music", "~/Movies", "~/Pictures"]
    );
}

// -- return to backup --

const EXCLUSION_ATTRIBUTE: &str = "com.apple.metadata:com_apple_backup_excludeItem";

/// Excludes `dirs` inside `home` and registers them, as an earlier version would have.
fn register(home: &TempDir, config: &TempDir, dirs: &[&str]) {
    let paths: Vec<String> = dirs
        .iter()
        .map(|dir| {
            let path = home.path().join(dir);
            xattr::set(&path, EXCLUSION_ATTRIBUTE, b"excluded").unwrap();
            format!("\"{}\"", path.display())
        })
        .collect();
    std::fs::write(
        config.path().join("registry.json"),
        format!(r#"{{"paths": [{}]}}"#, paths.join(",")),
    )
    .unwrap();
}

fn run_output(home: &TempDir, config: &TempDir, args: &[&str]) -> (String, String) {
    let mut cmd = cargo_bin_cmd!("veiled");
    for var in GIT_HOOK_VARS {
        cmd.env_remove(var);
    }
    let output = cmd
        .env("HOME", home.path())
        .env("VEILED_CONFIG_DIR", config.path())
        .env_remove("XDG_CONFIG_HOME")
        .args(args)
        .arg("run")
        .output()
        .unwrap();
    assert!(output.status.success(), "{output:?}");
    (
        String::from_utf8_lossy(&output.stdout).into_owned(),
        String::from_utf8_lossy(&output.stderr).into_owned(),
    )
}

fn assert_returned(home: &TempDir, config: &TempDir, dirs: &[&str]) {
    let managed = excluded(home, config);
    for dir in dirs {
        assert!(
            !managed.iter().any(|path| path == dir),
            "{dir} still listed"
        );
        assert!(!is_excluded(&home.path().join(dir)), "{dir} still excluded");
    }
}

fn assert_kept(home: &TempDir, config: &TempDir, dirs: &[&str]) {
    let managed = excluded(home, config);
    for dir in dirs {
        assert!(managed.iter().any(|path| path == dir), "{dir} not listed");
        assert!(is_excluded(&home.path().join(dir)), "{dir} not excluded");
    }
}

#[test]
fn run_returns_unconfirmed_exclusions_to_the_backup() {
    let dirs = ["p/target", "p/tmp", "p/.tmp"];
    let (home, config) = home_with(&[], &dirs);
    register(&home, &config, &dirs);

    let (stdout, stderr) = run_output(&home, &config, &[]);

    assert_returned(&home, &config, &dirs);
    assert!(
        stdout.contains("Returned to backup: 3 exclusions"),
        "{stdout}"
    );
    assert!(!stdout.contains("Re-applied"), "{stdout}");
    assert!(!stderr.contains("p/target"), "{stderr}");
}

#[test]
fn run_keeps_names_that_need_no_sibling() {
    let dirs = ["p/node_modules", "p/photos"];
    let (home, config) = home_with(&[], &dirs);
    register(&home, &config, &dirs);

    let (stdout, _) = run_output(&home, &config, &[]);

    assert_kept(&home, &config, &dirs);
    assert!(!stdout.contains("Returned"), "{stdout}");
}

#[test]
fn run_keeps_an_extra_exclusion() {
    let (home, config) = home_with_rules("extra_exclusions = [\"~/p/tmp\"]\n", &[], &["p/tmp"]);
    register(&home, &config, &["p/tmp"]);

    run_output(&home, &config, &[]);

    assert_kept(&home, &config, &["p/tmp"]);
}

#[test]
fn run_keeps_exclusions_a_rule_confirms() {
    let dirs = ["a/target", "a/tmp", "b/.tmp"];
    let (home, config) = home_with_rules(
        "[[rules]]\nname = \"tmp\"\nsiblings = [\"tmp.lock\"]\n[[rules]]\nname = \".tmp\"\n",
        &["a/Cargo.toml", "a/tmp.lock"],
        &dirs,
    );
    register(&home, &config, &dirs);

    run_output(&home, &config, &[]);

    assert_kept(&home, &config, &dirs);
}

#[test]
fn run_returns_a_custom_name_whose_sibling_is_gone() {
    let (home, config) = home_with_rules(
        "[[rules]]\nname = \"generated\"\nsiblings = [\"buf.yaml\"]\n",
        &["a/buf.yaml"],
        &["a/generated"],
    );
    run_output(&home, &config, &[]);
    assert_kept(&home, &config, &["a/generated"]);
    std::fs::remove_file(home.path().join("a/buf.yaml")).unwrap();

    run_output(&home, &config, &[]);

    assert_returned(&home, &config, &["a/generated"]);
}

#[test]
fn run_keeps_what_the_nearest_repository_ignores() {
    // `cache` is ignored itself, `tmp` lies inside an ignored folder.
    let dirs = ["repo/cache", "repo/scratch/tmp"];
    let (home, config) = home_with(&["repo/cache/data", "repo/scratch/tmp/data"], &[]);
    git(&home.path().join("repo"), &["init", "--quiet"]);
    std::fs::write(home.path().join("repo/.gitignore"), "cache/\nscratch/\n").unwrap();
    register(&home, &config, &dirs);

    run_output(&home, &config, &[]);

    assert_kept(&home, &config, &dirs);
}

#[test]
fn run_returns_what_only_the_home_repository_ignores() {
    let (home, config) = home_with(&["tmp/data"], &[]);
    git(home.path(), &["init", "--quiet"]);
    std::fs::write(home.path().join(".gitignore"), "tmp/\n").unwrap();
    register(&home, &config, &["tmp"]);

    run_output(&home, &config, &[]);

    assert_returned(&home, &config, &["tmp"]);
}

#[test]
fn run_keeps_an_exclusion_while_git_fails() {
    let (home, config) = home_with(&["repo/tmp/data"], &[]);
    let dot_git = home.path().join("repo/.git");
    std::fs::write(&dot_git, "gitdir: /nonexistent\n").unwrap();
    register(&home, &config, &["repo/tmp"]);

    run_output(&home, &config, &[]);
    assert_kept(&home, &config, &["repo/tmp"]);

    std::fs::remove_file(dot_git).unwrap();
    run_output(&home, &config, &[]);
    assert_returned(&home, &config, &["repo/tmp"]);
}

#[test]
#[cfg(target_os = "macos")]
fn run_keeps_an_exclusion_it_cannot_remove() {
    use std::os::unix::fs::PermissionsExt;

    let (home, config) = home_with(&[], &["p/tmp"]);
    register(&home, &config, &["p/tmp"]);
    let dir = home.path().join("p/tmp");
    std::fs::set_permissions(&dir, std::fs::Permissions::from_mode(0o555)).unwrap();

    let (stdout, stderr) = run_output(&home, &config, &[]);

    assert_kept(&home, &config, &["p/tmp"]);
    assert!(stderr.contains("warning:"), "{stderr}");
    assert!(stderr.contains(dir.to_str().unwrap()), "{stderr}");
    assert!(!stdout.contains("Returned"), "{stdout}");
    std::fs::set_permissions(&dir, std::fs::Permissions::from_mode(0o755)).unwrap();
}

#[test]
fn run_recalculates_the_saved_space_after_a_return() {
    let (home, config) = home_with(&[], &["p/node_modules", "p/tmp"]);
    std::fs::write(home.path().join("p/node_modules/file"), [0; 2048]).unwrap();
    std::fs::write(home.path().join("p/tmp/file"), [0; 4096]).unwrap();
    register(&home, &config, &["p/node_modules", "p/tmp"]);

    run_output(&home, &config, &[]);

    let registry = std::fs::read_to_string(config.path().join("registry.json")).unwrap();
    assert!(registry.contains("\"saved_bytes\": 2048"), "{registry}");
}

#[test]
fn verbose_run_shows_each_returned_path() {
    let (home, config) = home_with(&[], &["p/tmp", "p/.tmp"]);
    register(&home, &config, &["p/tmp", "p/.tmp"]);

    let (stdout, stderr) = run_output(&home, &config, &["--verbose"]);

    assert!(
        stdout.contains("Returned to backup: 2 exclusions"),
        "{stdout}"
    );
    for dir in ["p/tmp", "p/.tmp"] {
        let path = home.path().join(dir);
        let line = format!("returned to backup: {}", path.display());
        assert!(stderr.lines().any(|l| l.ends_with(&line)), "{stderr}");
    }
}

// -- dry run --

fn dry_run(home: &TempDir, config: &Path) -> String {
    let mut cmd = cargo_bin_cmd!("veiled");
    for var in GIT_HOOK_VARS {
        cmd.env_remove(var);
    }
    let output = cmd
        .env("HOME", home.path())
        .env("VEILED_CONFIG_DIR", config)
        .args(["run", "--dry-run"])
        .output()
        .unwrap();
    assert!(output.status.success(), "{output:?}");
    String::from_utf8_lossy(&output.stdout).into_owned()
}

/// The paths listed under `heading`, relative to `home`.
fn group(home: &TempDir, stdout: &str, heading: &str) -> Vec<String> {
    let prefix = format!("  {}/", home.path().display());
    stdout
        .lines()
        .skip_while(|line| *line != heading)
        .skip(1)
        .map_while(|line| line.strip_prefix(&prefix))
        .map(String::from)
        .collect()
}

#[test]
fn dry_run_lists_only_the_confirmed_artifact_without_changes() {
    let (home, config) = home_with(&["a/Cargo.toml"], &["a/target", "b/target"]);
    let before = fs::read(config.path().join("config.toml")).unwrap();

    let stdout = dry_run(&home, config.path());

    assert_eq!(group(&home, &stdout, "Would exclude:"), ["a/target"]);
    assert!(!stdout.contains("b/target"), "{stdout}");
    assert!(!is_excluded(&home.path().join("a/target")));
    assert!(!config.path().join("registry.json").exists());
    assert_eq!(fs::read(config.path().join("config.toml")).unwrap(), before);
}

#[test]
fn dry_run_groups_exclusions_to_re_apply_and_to_return() {
    let dirs = ["p/node_modules", "p/tmp"];
    let (home, config) = home_with(&[], &dirs);
    register(&home, &config, &["p/tmp"]);
    let registry = format!(
        r#"{{"paths": ["{0}/p/tmp", "{0}/p/node_modules"]}}"#,
        home.path().display()
    );
    fs::write(config.path().join("registry.json"), &registry).unwrap();

    let stdout = dry_run(&home, config.path());

    assert_eq!(group(&home, &stdout, "Would re-apply:"), ["p/node_modules"]);
    assert_eq!(group(&home, &stdout, "Would return to backup:"), ["p/tmp"]);
    assert!(!stdout.contains("Would exclude:"), "{stdout}");
    assert!(!is_excluded(&home.path().join("p/node_modules")));
    assert!(is_excluded(&home.path().join("p/tmp")));
    assert_eq!(
        fs::read_to_string(config.path().join("registry.json")).unwrap(),
        registry
    );
}

#[test]
fn dry_run_creates_no_files() {
    let home = TempDir::new().unwrap();
    fs::create_dir_all(home.path().join("p/node_modules")).unwrap();
    let parent = TempDir::new().unwrap();
    let config = parent.path().join("veiled");

    let stdout = dry_run(&home, &config);

    assert_eq!(group(&home, &stdout, "Would exclude:"), ["p/node_modules"]);
    assert!(!config.exists());
}

#[test]
fn dry_run_previews_the_scope_of_a_pending_migration_without_migrating() {
    for (name, content) in [
        ("config.toml", OLD_DEFAULT),
        (
            "config.json",
            r#"{"searchPaths": ["~/Projects", "~/Developer"], "autoUpdate": false}"#,
        ),
    ] {
        let sandbox = Sandbox::new();
        fs::write(sandbox.file(name), content).unwrap();
        fs::create_dir_all(sandbox.home.path().join("work/node_modules")).unwrap();
        let before = sandbox.files();

        let stdout = dry_run(&sandbox.home, sandbox.config_dir.path());

        assert_eq!(
            group(&sandbox.home, &stdout, "Would exclude:"),
            ["work/node_modules"],
            "{name}"
        );
        assert_eq!(sandbox.files(), before, "{name}");
    }
}
