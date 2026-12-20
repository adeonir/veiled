# AGENTS.md

This file provides guidance to coding agents when working with code in this repository.

## Project

Veiled CLI is a macOS CLI that automatically excludes development artifacts (node_modules, target, .venv, etc.) from Time Machine backups using `tmutil`. It scans the home folder by default, identifies ignorable paths via `.gitignore`, built-in rules, and custom rules, and runs as a daily `launchd` daemon.

## Commands

The Rust crate lives in `rust/`; run the `cargo` commands from that folder. The Swift package (`Package.swift`, `Sources/`, `Tests/`) is at the repository root.

```bash
cargo build                    # Debug build
cargo build --release          # Release build (strip + LTO)
cargo test                     # Run all tests (unit + integration)
cargo test help_displays       # Run a single test by name
cargo fmt -- --check           # Check formatting
cargo clippy --all-targets -- -D warnings    # Lint with pedantic clippy (warnings are errors)
swift test                     # Swift package tests (from the repository root)
```

Pre-commit hooks (via lefthook) run fmt, clippy, and tests in parallel on every commit.

## Architecture

```
rust/src/
  main.rs          # Entrypoint: parses CLI args, sets up OnceLock<bool> verbose global, dispatches to command modules
  cli.rs           # clap derive structs: Cli (Parser with global --verbose flag) and Commands (Subcommand enum)
  builtins.rs      # Known artifact directory names with the sibling files that confirm each one; merges custom rules
  config.rs        # Config load/validate/save from ~/.config/veiled/config.toml with tilde expansion, custom rules, scope migration, and exclusive file locking
  daemon.rs        # SMAppService registration for the daily agent (register/unregister, state, bundled plist and program paths)
  registry.rs      # Tracks managed exclusions in ~/.config/veiled/registry.json (add/remove/list/contains) with exclusive file locking via LockedRegistry
  disksize.rs      # Parallel directory size calculation and human-readable formatting (KB/MB/GB)
  scanner.rs       # Scans search paths (git-ignored dirs + name search with sibling check + home protections) and finds exclusions to return to the backup
  tmutil.rs        # Manages Time Machine exclusions via xattr (add/remove/check), with one result per path on batch add and remove
  updater.rs       # GitHub Releases version check, binary download with SHA-256 checksum validation and atomic replacement
  commands/
    mod.rs          # Re-exports all command modules
    run.rs          # Migrate, auto-update (24h cooldown), prune, return, re-apply, and scan; --dry-run previews without writing
    list.rs         # Print all managed exclusion paths
    status.rs       # Diagnostics (bundled plist, registration state, program, config validity), exclusion count, and saved space
    add.rs          # Add custom directory to exclusions (validates path, updates config + registry + tmutil)
    remove.rs       # Remove a directory from exclusions (unregisters from registry + config + tmutil)
    reset.rs        # Remove all exclusions (confirmation prompt, --yes to bypass)
    start.rs        # Activate the agent via SMAppService (runs initial scan only if registry is empty)
    stop.rs         # Deactivate the agent registration
    update.rs       # Check for updates, install the latest version, and restart/activate the daemon
rust/tests/
  cli.rs           # Integration tests using assert_cmd + predicates (runs the compiled binary)
```

The CLI uses clap derive macros. Each subcommand is a variant in `Commands` enum (cli.rs), and `main.rs` matches on it to call the corresponding `commands::{name}::execute()` function. Doc comments on enum variants become the `--help` descriptions. The top-level `about` text is derived from the Cargo.toml `description` field at compile time. All commands return `Result<(), Box<dyn std::error::Error>>`; main catches errors, prints them in red via `console::style`, and exits non-zero.

Config uses `#[serde(default)]` with TOML format and `snake_case` keys. Partial configs fill missing fields from defaults. All path fields undergo tilde expansion after loading (tilde notation is preserved on save). Legacy `config.json` files are automatically converted to `config.toml` on first load. An invalid config is an error: `run`, `add`, `remove`, and `reset` stop without changing files or exclusions. A missing or empty file uses the defaults. The tmutil module uses the `xattr` crate to directly read/write the `com.apple.metadata:com_apple_backup_excludeItem` extended attribute instead of spawning tmutil processes, making add/remove/check operations near-instant.

A new config has `search_paths = ["~"]`, `ignore_paths` with `~/.Trash`, `~/Library`, `~/Downloads`, `~/Music`, `~/Movies`, and `~/Pictures`, and the marker `config_version = 2`.

Custom rules are `[[rules]]` tables with `name` and optional `siblings`. Without siblings the name alone decides; repeated rules for a name add up their siblings, and one without siblings makes the name decide. A rule is invalid when the name is missing, empty, contains a slash, or is on the built-in list, when a value has the wrong type, or when it has an unknown field. `tmp` and `.tmp` are not on the built-in list, so rules can use them.

Migration (`config::migrate`, run only by `run` without `--dry-run`) applies to a config without `config_version`: when `search_paths` is exactly `~/Projects` and `~/Developer` in any order, or the key is absent, the scope becomes `~` (keeping either folder that is a symlink to outside the home folder) and `~/Music`, `~/Movies`, and `~/Pictures` are added to `ignore_paths`. Any other list stays. All of them receive the marker, and a marked config never migrates again. It edits the document with `toml_edit` to keep comments and unknown keys, prints nothing, and stops `run` before the scan if the write fails. A new default must never fill in the marker on an existing file.

Scanner combines two strategies: `git ls-files --ignored --others --exclude-standard --directory` for repositories (all gitignored directories), and a directory traversal of the search paths that matches names from `builtins` and custom rules. A directory with a `.git` directory or `.git` file is a repository, which covers worktrees and submodules. Individual files are skipped to preserve recoverable data in backups. A name that requires a sibling matches only when one exists in the same parent folder; a refused folder is still traversed, git-ignored folders need no sibling, and `tmp`/`.tmp` are not built-in names. Git repos are scanned in parallel (8 thread chunks). Results are deduplicated. When `--verbose` is active, scanner logs git failures, skipped directories, refused folders with their expected siblings, and empty results to stderr.

Home protections: hidden directories directly under the home folder are skipped unless a search path is that directory or lies inside it; `extra_exclusions` paths are excluded even there; and when the home folder is itself a repository, its `.gitignore` is not applied (the name search and nested repositories still work).

`run` returns a registered exclusion to the backup (`scanner::unconfirmed`) when its name is `tmp`, `.tmp`, or requires a sibling, it is not in `extra_exclusions`, git does not ignore it (or the repository is the home folder), and no rule confirms it. A git failure or a failed attribute removal keeps the entry. A failure to exclude one path warns and leaves the other paths registered. `run --dry-run` uses the config that migration would produce, writes nothing, and skips auto-update.

`status` shows whether the bundled plist is in place; if so, what registration state SMAppService reports and whether the program inside the bundle exists; and whether the config is valid. It exits successfully when it finds problems, and does not migrate.

Data files live in `~/.config/veiled/`: `config.toml` (user settings) and `registry.json` (managed exclusions, cached saved bytes, and last update check timestamp). Both Config and Registry use exclusive file locking and a `load_from`/`save_to` pattern that accepts a `&Path` argument, allowing unit tests to use `tempfile::TempDir` instead of touching the real config directory. Integration tests in `rust/tests/cli.rs` use `assert_cmd` with `cargo_bin_cmd!("veiled")` to run the compiled binary.

## Quality Gates

All five must pass before any change is considered complete:

1. `cargo fmt -- --check` (in `rust/`)
2. `cargo clippy --all-targets -- -D warnings` (in `rust/`)
3. `cargo test` (in `rust/`)
4. `swift test` (at the repository root)
5. `xcodebuild test -project App/Veiled.xcodeproj -scheme VeiledApp -destination 'platform=macOS' -only-testing:VeiledTests`

`VeiledUITests` requires an interactive Automation Mode session and is not run in CI.

## Workflow

- Plan features with the `write-spec` skill, break them down with `to-tasks`, and build them with `implement`; specs and tasks live in the issue tracker
- Before calling a Linear MCP tool from `execute`, read its signature with `search({ query: '<tool>', namespace: 'linear' })`; do not guess argument keys
- Only a spec's Expected behavior and Implementation decisions state requirements; risks, problem statements, and external preconditions in PRDs and specs are context, not requirements
- Always use the `git-helpers` skill for commits, code reviews, and pull requests
- Before proposing a feature, check the earlier PRDs and specs in `.artifacts/features/` and `docs/` (both git-ignored)

## Conventions

- Rust edition 2024, rustfmt edition 2024
- Clippy pedantic lints enabled (`[lints.clippy]` in Cargo.toml)
- Release profile: `strip = true`, `lto = true`
- Indentation: 4 spaces for Rust and Swift, 2 spaces for everything else (see .editorconfig)
- Terminal output: `console` crate for colors, `indicatif` for spinners
- HTTP requests: `ureq` crate for GitHub API calls (updater)
- File locking: `fs2` crate for exclusive flock on registry
- Checksums: `sha2` crate for SHA-256 binary validation
- Extended attributes: `xattr` crate for Time Machine exclusion management

## Rules

Read the matching file under `.agents/rules/` before starting the work it covers:

| When | Read |
|---|---|
| Adding or moving Swift files, or adding a Swift target | `.agents/rules/project-structure.md` |
