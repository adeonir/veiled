# Veiled CLI

A macOS CLI to automatically exclude development artifacts from Time Machine backups.

Time Machine doesn't support wildcard exclusion rules -- only absolute paths. That means `node_modules`, `.next`, `dist`, `target`, `.venv`, and other build artifacts get backed up by default, making backups slower and larger than they need to be.

**veiled** scans your home folder, identifies what doesn't need to be backed up using `.gitignore`, a built-in list of known directories, custom rules, and custom exclusions, then applies the exclusions via `tmutil`. It runs as a daily daemon with zero intervention after setup.

## Install

```sh
brew install --cask adeonir/tap/veiled
```

## Quick start

```sh
veiled start
```

This activates the daily daemon. On first run, it also performs an immediate scan to exclude all recognized development artifacts from Time Machine.

## Usage

```sh
veiled run                # Run a scan and exclude development artifacts
veiled run --dry-run      # Show what a run would change, without changing anything
veiled list               # List all paths currently excluded by veiled
veiled status             # Show diagnostics, exclusion count, and saved space
veiled status --refresh   # Recalculate saved space from current exclusions
veiled add <path>         # Add a custom directory to the exclusion list
veiled remove <path>      # Remove a directory from the exclusion list
veiled reset              # Remove all exclusions managed by veiled
veiled reset --yes        # Skip confirmation prompt
veiled start              # Install binary and activate the daily daemon
veiled stop               # Deactivate daemon and remove the launch agent
veiled update             # Check for updates and install the latest version
veiled --verbose <cmd>    # Enable diagnostic output on stderr
```

### Preview a run

`veiled run --dry-run` lists what a run would exclude, re-apply, and return to the backup, one path per line, grouped by action. It changes no attributes, registry, or config, creates no files, and does not migrate the config or check for updates. With a pending [migration](#migration), the preview uses the scope that would result from it. An invalid config ends the command with an error.

### Diagnostics

`veiled status` shows:

- whether the launchd plist is installed
- with the plist installed, whether the daemon is loaded in `launchd` and whether the binary it runs exists
- whether `config.toml` is valid

The checks appear even with no exclusions. `status` ends successfully when it finds problems, is not blocked by an invalid config, and does not migrate the config.

## Configuration

veiled stores its configuration at `~/.config/veiled/config.toml`. If the file doesn't exist, it's created with default values on first run.

```toml
# Directories to scan for projects
search_paths = ["~"]

# Additional paths to exclude beyond the built-in list
extra_exclusions = []

# Paths to skip entirely during scans
ignore_paths = ["~/.Trash", "~/Library", "~/Downloads", "~/Music", "~/Movies", "~/Pictures"]

# Check for new versions automatically when running a scan
auto_update = true

# Migration marker, managed by veiled
config_version = 2

# Optional custom rules, one table per rule
[[rules]]
name = "generated"
siblings = ["codegen.yml"]
```

- **search_paths** -- Directories to scan for projects. Defaults to `["~"]`, the home folder.
- **extra_exclusions** -- Additional directory paths to exclude beyond the built-in list. Defaults to `[]`.
- **ignore_paths** -- Paths to skip entirely during scans. A folder listed here stays in the backup, even when its name matches or git ignores it; a path in `extra_exclusions` is still excluded. A folder found by its name, such as `vendor`, is excluded or kept as a whole: listing a folder inside it has no effect, so list the folder itself. Defaults to `["~/.Trash", "~/Library", "~/Downloads", "~/Music", "~/Movies", "~/Pictures"]`.
- **auto_update** -- Check for new versions automatically when running a scan. Defaults to `true`.
- **config_version** -- Marks a config that needs no [migration](#migration).
- **rules** -- [Custom rules](#custom-rules). Defaults to none.

A missing or empty file uses the default values. With an invalid `config.toml`, `run`, `add`, `remove`, and `reset` stop with an error and change no files or exclusions.

**veiled** checks for new versions automatically during scans and updates itself. You can disable this by setting `auto_update` to `false` in the configuration, or run `veiled update` manually at any time.

### Custom rules

A `[[rules]]` table adds a folder name to the names veiled looks for.

- `name` is the folder name.
- `siblings` is optional. It lists files or directories that confirm the folder, and `*` works as a wildcard. One match in the same parent folder is enough.
- A rule without `siblings`, or with an empty list, excludes by name alone.
- Rules that repeat a name add up their siblings. If one of them has no siblings, the name alone decides.
- `tmp` and `.tmp` can be used, because they are not on the built-in list.

A rule is invalid when the name is missing, empty, contains a slash, or is already on the built-in list, when a value has the wrong type, or when the rule has an unknown field. An invalid rule makes the config invalid.

### Migration

The default scope used to be `~/Projects` and `~/Developer`. A `veiled run` without `--dry-run` migrates a config that has no `config_version`, without a message:

- A `search_paths` with exactly those two folders, in any order, becomes `["~"]`. If one of them is a symbolic link to a place outside the home folder, it stays in the list next to `~`.
- When the scope migrates, `~/Music`, `~/Movies`, and `~/Pictures` are added to `ignore_paths`.
- A config without the `search_paths` key is treated the same way.
- Any other list, including an empty one, stays as it is.

Every migrated config receives `config_version = 2` and is not migrated again. Comments and unknown keys are preserved, although a comment can move to another line inside a list. If the file cannot be written, `run` stops with an error and does not scan. An old `config.json` is converted to TOML and then follows the same rules.

## Requirements

- macOS 12 (Monterey) or later

## How it works

1. **Scans** your home folder, or the directories in `search_paths`, looking for development artifacts
2. **Identifies** what to exclude using `.gitignore` rules, a built-in list of known directories, custom rules, and any custom exclusions you define
3. **Applies** Time Machine exclusions for each matched path
4. **Runs daily** as a background daemon, so new projects are covered automatically

All exclusions are tracked in a local registry, so you can list, review, or reset them at any time.

### Home folder protections

These apply to every installation whose scan reaches the home folder:

- Hidden directories directly under the home folder, such as `~/.nvm`, `~/.vscode`, and `~/.cache`, are skipped. One is processed when it, or a path inside it, is in `search_paths`.
- A path in `extra_exclusions` is excluded even inside a hidden directory.
- When the home folder itself is a git repository, its `.gitignore` is not applied. The name search still applies, and repositories inside the home folder use their own `.gitignore`.

### Repositories and worktrees

A directory with a `.git` directory or a `.git` file is a repository, so the `.gitignore` of worktrees and submodules is read too.

### Sibling check

Some names are artifacts on their own and are excluded by name: `node_modules`, `.next`, `.nuxt`, `.turbo`, `.cache`, `.vite`, `.vercel`, `.output`, `.parcel-cache`, `.nyc_output`, `.venv`, `__pycache__`, `.mypy_cache`, `.pytest_cache`, `.gradle`, `Pods`, `.build`, and `.idea`.

The names below can also hold real data. The name search excludes them only when at least one accepted sibling, a file or directory, exists in the same parent folder:

| Folder | Accepted siblings |
| -- | -- |
| `dist` | `setup.py`, `package.json` |
| `build` | `pubspec.yaml`, `build.gradle`, `build.gradle.kts`, `setup.py` |
| `out`, `coverage` | `package.json` |
| `vendor` | `go.mod`, `composer.json`, `Gemfile` |
| `target` | `deps.edn`, `project.clj`, `pom.xml`, `Cargo.toml`, `build.sbt`, `plugins.sbt` |
| `venv` | `pyproject.toml`, `requirements.txt` |
| `bin`, `obj` | `*.csproj`, `*.fsproj` |
| `.cpcache` | `deps.edn` |
| `.shadow-cljs` | `shadow-cljs.edn` |
| `.dart_tool`, `.packages` | `pubspec.yaml` |
| `_build` | `mix.exs`, `dune-project` |
| `deps` | `mix.exs` |
| `elm-stuff` | `elm.json` |
| `.godot` | `project.godot` |
| `.stack-work` | `stack.yaml` |
| `.angular` | `angular.json` |
| `.svelte-kit` | `svelte.config.js` |
| `.yarn` | `.yarnrc.yml` |
| `bower_components` | `bower.json` |
| `cache` | `workspace.yml` |
| `.nox` | `noxfile.py` |
| `.tox` | `tox.ini` |
| `__pypackages__` | `pyproject.toml` |
| `renv` | `renv.lock` |
| `Carthage` | `Cartfile` |
| `DerivedData` | `*.xcodeproj` |
| `.terraform` | `.terraform.lock.hcl` |
| `.terraform.d` | `.terraformrc` |
| `.terragrunt-cache` | `terragrunt.hcl` |
| `cdk.out` | `cdk.json` |
| `.direnv` | `.envrc` |
| `.vagrant` | `Vagrantfile` |
| `.zig-cache`, `zig-out` | `build.zig` |

A folder that git ignores is excluded without this check, except when the repository is the home folder itself. A folder that fails the check is scanned like any other, so a `node_modules` inside it is still excluded. `veiled --verbose run` shows each refused folder and the siblings it expected.

### Return to backup

A run returns a registered exclusion to the backup, and removes it from the registry, when the folder is listed in `ignore_paths` and not in `extra_exclusions`. It also returns one when all of these hold:

- its name is `tmp`, `.tmp`, or one that requires a sibling
- it is not in `extra_exclusions`
- git does not ignore it, or the repository is the home folder itself
- no built-in or custom rule confirms it

The output shows how many returned, and `--verbose` shows each path. If git fails, or the attribute cannot be removed, the exclusion stays and a later run tries again.

## License

MIT
