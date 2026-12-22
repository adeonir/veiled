# AGENTS.md

This file provides guidance to coding agents when working with code in this repository.

## Project

Veiled automatically excludes development artifacts (node_modules, target, .venv, etc.) from Time Machine backups on macOS. It scans the home folder by default, identifies ignorable paths via `.gitignore`, built-in rules, and custom rules, and runs a daily scan through an agent that `SMAppService` registers with `launchd`. `Veiled.app` carries the `veiled` command line tool and the `VeiledAgent` program. The Swift package at the repository root builds both next to the `VeiledCore` library, which the app, the CLI, and the agent share.

Veiled is inspired by [Asimov](https://github.com/AsimovMac/asimov) and adds features on top of it.

## Commands

The Swift package (`Package.swift`, `Sources/`, `Tests/`) is at the repository root. Run the `swift` commands from there.

```bash
swift build                                                  # Debug build of all package products
swift build -c release --product veiled                      # Release build of the CLI
swift test                                                   # Run all package tests
swift test --filter RunScanTests                             # Run one test suite by name
xcodebuild test -project App/Veiled.xcodeproj -scheme VeiledApp -destination 'platform=macOS' -only-testing:VeiledTests    # Build the app and run its unit tests
```

Pre-commit hooks (via lefthook) run in parallel on every commit. A staged Swift file under `Sources/` or `Tests/`, or a staged `Package.swift`, runs `swift build` and `swift test`. A staged Swift file under `App/`, a staged `App/project.yml`, a staged Swift file under `Sources/`, or a staged `Package.swift` also runs an `xcodebuild build` of the app.

## Architecture

```
Package.swift                # Swift 6 package: the `veiled` and `VeiledAgent` executables and the `VeiledCore` library
Sources/
  VeiledCore/                # Library shared by the CLI, the agent, and the app
    CoreStore.swift          # Reads and writes core/config.json, core/registry.json, and core/scan.json under an exclusive lock; imports the legacy config.toml, config.json, and registry.json once; recovers a corrupt registry from the exclusion attributes
    Config.swift             # Settings, custom rules, and the scope migration
    TOMLReader.swift         # Reader for the TOML subset that config.toml uses
    Value.swift              # Parsed value shared by the TOML reader and the JSON files
    Registry.swift           # Managed exclusions and cached saved bytes
    ScanSummary.swift        # Summary of the last completed scan, as the state file holds it
    ExclusionOperations.swift # Add, remove, and reset of exclusions, shared by the app and the CLI; a failed save on add or remove restores the folder's attribute
    TimeMachine.swift        # Time Machine exclusions through the com.apple.metadata:com_apple_backup_excludeItem extended attribute, with one result per path on batch add and remove
    ArtifactScanner.swift    # Traverses the search paths: name search with the sibling check, home protections, and the extra exclusions
    GitScanner.swift         # git ls-files for the git-ignored directories of repositories, scanned in parallel chunks
    Reconfirmation.swift     # Returns unconfirmed exclusions to the backup and sets lost attributes again
    ScanRunner.swift         # Preview and apply of a scan against a CoreStore
    Builtins.swift           # Known artifact directory names with the sibling files that confirm each one; merges custom rules
    DiskSize.swift           # Concurrent directory size measurement and human-readable formatting (KB, MB, GB)
    DiskAccess.swift         # Probe for full disk access
    AgentService.swift       # SMAppService registration for the daily agent (register, unregister, state, bundled plist and program paths)
    AgentLaunchRefresh.swift # Registers the agent again when the app launches from a different bundle build
    LegacyAgentMigration.swift # Replaces the LaunchAgent of the pre-SMAppService CLI with the SMAppService registration
    PathLink.swift           # The `veiled` command link in PATH that the app creates on a direct download
    LoginShell.swift         # PATH of the person's login shell, where the app looks for the link folder
    DataChangeWatcher.swift  # Watches folders for changes and calls back once per event
    ScanNotice.swift         # The system notification for a completed scan
    VeiledVersion.swift      # Version of the app bundle that owns the running command
  VeiledCLI/                 # The `veiled` command line tool
    main.swift               # Entrypoint: parses the arguments, prints help and version output, and writes errors to stderr
    CLIInvocation.swift      # Argument parser and the CommandName table with the summary, option, and help text of each command
    CLICommand.swift         # CLICommand enum and execute(), which runs the legacy agent migration for commands that change state and dispatches to the command functions
    RunScan.swift            # run: preview with --dry-run, or apply and save the scan summary
    ManagedState.swift       # list and status
    ExclusionCommands.swift  # add, remove, and reset
    AgentCommands.swift      # start and stop; start runs an initial scan when the registry is empty
    TerminalStyle.swift      # Colors for headings, commands, and arguments, only when stdout is a terminal and NO_COLOR is not set
    UpdateCommand.swift      # update: delegates to the Sparkle command line tool inside the app bundle
  VeiledAgent/               # The scheduled agent
    main.swift               # Runs the `veiled-cli` program beside it with `run`, records the summary or the failure, and posts the notification
Tests/
  VeiledCoreTests/           # Unit tests for VeiledCore
  VeiledCLITests/            # Tests that run the built `veiled` executable with VEILED_CONFIG_DIR set to a temporary folder, and start and stop with stand-in agent operations
  VeiledAgentTests/          # Tests that run a copy of the built agent beside a script in place of `veiled-cli`
App/
  project.yml                # XcodeGen spec for Veiled.xcodeproj; Veiled.app embeds `veiled` and `VeiledAgent` from the package
  Veiled/, UnitTests/, UITests/   # The SwiftUI app and its tests
scripts/
  check-cli                  # Runs `swift test`, or a built `veiled` executable, inside a sandbox
  release.sh                 # Builds, signs, and notarizes Veiled.app and generates the Sparkle appcast
  publish.sh                 # Tags and publishes the signed ZIP and appcast
```

`CLIRequest.parse` in `CLIInvocation.swift` reads the arguments, and `CommandName` holds the summary, the option, and the help text of each command. `main.swift` prints the help or version output, or calls `execute` in `CLICommand.swift`. `execute` runs the legacy agent migration, except for `status`, `list`, and `run --dry-run`, and then the function of the command. `main.swift` writes a thrown error to stderr with an `error: ` prefix. A usage error exits with status 2, and any other error exits with status 1.

`CoreStore` keeps the settings in `core/config.json` with `snake_case` keys. A missing key takes its default. Paths expand from `~` when the config loads, and a save writes the `~` notation back. When no core file exists and a legacy `config.toml` or `config.json` is present, `loadConfig` reads the legacy file, applies the migration, writes the core file, and removes the legacy file. `TOMLReader` parses `config.toml`, and a legacy `config.json` holds camelCase keys. An invalid config is an error: `run`, `add`, `remove`, and `reset` stop without changing files or exclusions. A missing or empty file uses the defaults. `TimeMachine` reads and writes the `com.apple.metadata:com_apple_backup_excludeItem` extended attribute directly, so adding, removing, and checking an exclusion starts no `tmutil` process.

A new config has `search_paths = ["~"]` and `ignore_paths` with `~/.Trash`, `~/Library`, `~/Downloads`, `~/Music`, `~/Movies`, and `~/Pictures`. The migration is the only writer of the marker `config_version = 2`.

Custom rules are `[[rules]]` tables in a legacy `config.toml` and `rules` entries in `core/config.json`. Each has a `name` and optional `siblings`. Without siblings the name alone decides; repeated rules for a name add up their siblings, and one without siblings makes the name decide. A rule is invalid when the name is missing, empty, contains a slash, or is on the built-in list, when a value has the wrong type, or when it has an unknown field. `tmp` and `.tmp` are not on the built-in list, so rules can use them.

Migration (`RawConfig.migrate`) applies to a config without `config_version`. When `search_paths` is exactly `~/Projects` and `~/Developer` in any order, or the key is absent, the scope becomes `~` (keeping either folder that is a symlink to outside the home folder). When `ignore_paths` is present, `~/Music`, `~/Movies`, and `~/Pictures` are added to it. Any other list stays. Every unmarked config receives the marker, and a marked config never migrates again. `run` without `--dry-run` persists the migration through `loadConfig`, and a failed write stops `run` before the scan. `run --dry-run` applies the migration in memory only. The core file is JSON, so a comment or an unknown top-level key in a legacy `config.toml` does not carry over.

`ArtifactScanner` combines two strategies. `GitScanner` runs `git ls-files --ignored --others --exclude-standard --directory` in each repository for its git-ignored directories. `ArtifactScanner.traverse` walks the search paths and matches names from `Builtins` and the custom rules. A directory with a `.git` directory or `.git` file is a repository, which covers worktrees and submodules. Individual files are skipped to preserve recoverable data in backups. A name that requires a sibling matches only when one exists in the same parent folder; a refused folder is still traversed, git-ignored folders need no sibling, and `tmp` and `.tmp` are not built-in names. Git repositories are scanned in parallel chunks. Results are deduplicated. When `--verbose` is active, the CLI prints git failures, skipped directories, refused folders with their expected siblings, and empty results to stderr.

Home protections: hidden directories directly under the home folder are skipped unless a search path is that directory or lies inside it; `extra_exclusions` paths are excluded even there; and when the home folder is itself a repository, its `.gitignore` is not applied (the name search and nested repositories still work).

`ignore_paths` also filters the results of both strategies. A git-ignored parent that git lists along with an `ignore_paths` folder inside it is not excluded, unless the name search finds that parent: a folder found by name is excluded or kept as a whole. `run` returns a registered exclusion to the backup (`Reconfirmation.unconfirmed`) when it, a folder above it, or such a folder inside it is listed in `ignore_paths` and it is not in `extra_exclusions`. It also returns one when its name is `tmp`, `.tmp`, or requires a sibling, it is not in `extra_exclusions`, git does not ignore it (or the repository is the home folder), and no rule confirms it. A git failure or a failed attribute removal keeps the entry. A failure to exclude one path warns and leaves the other paths registered. An applied scan also drops a registered path that is no longer a directory (a symbolic link to a directory counts as not one, and an `extra_exclusions` path that is a link is not excluded), and it sets the attribute again on a registered folder that lost it. When a link replaced a registered folder and its target can still be excluded, the registry keeps the target in `linked_targets`, and the Overview offers to include it in the backup. A scan in the app whose preview is empty drops the stale entries and saves its summary, without a second search. The attributes and the registry change under the exclusive lock of `CoreStore`. `run --dry-run` uses the config that migration would produce and writes nothing.

`Veiled.app` carries what the agent and `update` need. The app's executable is `Contents/MacOS/Veiled`, and the CLI is `Contents/MacOS/veiled-cli` because `veiled` is the same file name on a case-insensitive filesystem; the link in PATH and the Homebrew cask expose it as `veiled`. `start` registers the agent that `Contents/Library/LaunchAgents/com.veiled.agent.plist` defines, a daily run at 3 a.m., and runs an initial scan when the registry is empty. `update` runs the Sparkle command line tool that the bundle ships beside the CLI. A `veiled` that `swift build` produced has no bundle, so `update` stops with `update requires the Veiled app bundle` and `status` reports the plist as not installed.

`status` prints whether the agent plist is in the bundle. When the plist is present, `status` prints the state that `SMAppService` reports and whether the agent program in the bundle exists. `status` then prints whether the config is valid, and the exclusion count with the saved space. It exits successfully when it finds problems, and does not migrate the config. `--refresh` measures the saved space again.

Data files live in `~/.config/veiled/`, or in the folder that `VEILED_CONFIG_DIR` names: `core/config.json` (settings), `core/registry.json` (managed exclusions, cached saved bytes, and linked targets), and `core/scan.json` (the summary of the last scan). `CoreStore` takes its directory as an initializer argument, so unit tests pass a temporary folder. Every write runs under an exclusive `flock` on `core/.lock` and goes through a temporary file renamed over the target. The tests in `Tests/VeiledCLITests` run the built `veiled` executable with `VEILED_CONFIG_DIR` set to a temporary folder.

## Quality Gates

Run the gates that exercise the change. All three must pass before a change to Swift code or its build configuration is considered complete:

1. `swift build` (at the repository root)
2. `swift test` (at the repository root)
3. `xcodebuild test -project App/Veiled.xcodeproj -scheme VeiledApp -destination 'platform=macOS' -only-testing:VeiledTests`

CI runs `swift test` as `scripts/check-cli swift`.

`VeiledUITests` requires an interactive Automation Mode session and is not run in CI.

## Workflow

- Plan features with the `write-spec` skill, break them down with `to-tasks`, and build them with `implement`; specs and tasks live in the issue tracker
- Before calling a Linear MCP tool from `execute`, read its signature with `search({ query: '<tool>', namespace: 'linear' })`; do not guess argument keys
- Only a spec's Expected behavior and Implementation decisions state requirements; risks, problem statements, and external preconditions in PRDs and specs are context, not requirements
- Always use the `git-helpers` skill for commits, code reviews, and pull requests
- Before proposing a feature, check the earlier PRDs and specs in `.artifacts/features/` and `docs/` (both git-ignored)

## Conventions

- Swift 6: `swift-tools-version: 6.0` in `Package.swift` and `SWIFT_VERSION: "6.0"` in `App/project.yml`
- Indentation: follow `.editorconfig` (4 spaces for Swift and files under `scripts/`)
- Tests use a temporary folder in place of `~/.config/veiled`: CLI and UI tests set `VEILED_CONFIG_DIR`, and core tests pass the folder to `CoreStore`
- Terminal output: the CLI writes results to stdout with `print`, and writes errors, warnings, and `--verbose` diagnostics to stderr with the prefixes `error: `, `warning: `, and `verbose: `
- File locking: `flock` on `core/.lock` in `CoreStore.locked`
- Extended attributes: `setxattr`, `removexattr`, and `getxattr` from Darwin in `TimeMachine`

## Rules

Read the matching file under `.agents/rules/` before starting the work it covers:

| When | Read |
|---|---|
| Adding or moving Swift files, or adding a Swift target | `.agents/rules/project-structure.md` |
