# Veiled usage guide

This guide is the reference for the app, the `veiled` command, the scan rules, and the configuration file. To install Veiled and run a first scan, start with the [README](README.md).

- [App](#app)
- [Command line](#command-line)
- [Keep a folder in the backup](#keep-a-folder-in-the-backup)
- [What a scan excludes](#what-a-scan-excludes)
- [What a scan returns to the backup](#what-a-scan-returns-to-the-backup)
- [Configuration](#configuration)

## App

The menu bar popover shows the last scan, the next scan, and the space saved. Everything else is in the dashboard:

| Pane | What you can do |
| --- | --- |
| **Overview** | Run a scan, and see the space saved, the daily scan, and the state of the configuration |
| **Exclusions** | Search, add, and remove excluded folders, and measure the space saved again |
| **Scan Locations** | Choose the folders to scan and the folders to ignore |
| **Rules** | Exclude more folders by name |
| **Automation** | Turn on the daily scan, and launch Veiled at login |
| **Updates** | Check for updates and, on a direct download, turn the `veiled` command on or off |

In **Scan Now**, an unchecked folder is left out of that one scan only. The daily scan runs at 3 a.m., even when the app is closed, and applies its changes without a review. If you allow notifications, Veiled sends one when a daily scan changes something or fails.

### Updates

An update replaces the whole app, including the `veiled` command. While the app is open, it checks for new versions and asks before it installs one. To check yourself, click **Check for Updates** in **Updates**. To check and install from the terminal, run `veiled update`.

## Command line

```sh
veiled run                # Run a scan and exclude development artifacts
veiled run --dry-run      # Show what a run would change, without changing anything
veiled list               # List all paths that Veiled excludes
veiled status             # Show diagnostics, exclusion count, and saved space
veiled status --refresh   # Recalculate saved space from current exclusions
veiled add <path>         # Add a custom directory to the exclusion list
veiled remove <path>      # Return a directory to the backup until a scan finds it again
veiled reset              # Remove all exclusions, until a scan finds them again
veiled reset --yes        # Skip confirmation prompt
veiled start              # Activate the daily daemon
veiled stop               # Deactivate the daily daemon
veiled update             # Check for updates and install the latest version
veiled --verbose <cmd>    # Enable diagnostic output on stderr
```

Homebrew installs the `veiled` command. After a direct download, the app tries to install it when it opens, and **Command-line tool** in **Updates** turns it on or off.

### `veiled start`

`veiled start` turns on the same daily scan as the app. If Veiled manages no exclusions yet, it also runs a first scan immediately and applies the changes. To see those changes first, run `veiled run --dry-run`.

### `veiled run --dry-run`

`veiled run --dry-run` lists what a run would exclude, re-apply, and return to the backup, one path per line, grouped by action. It changes no attributes, registry, or config, creates no files, and does not migrate the config. With a pending [migration](#migration), the preview uses the scope that would result from it. An invalid config ends the command with an error.

### `veiled status`

`veiled status` shows:

- whether the app bundle contains the launch agent plist
- with the plist present, whether the daemon is registered and whether the program it runs exists
- whether the config is valid

The checks appear even with no exclusions. `status` ends successfully when it finds problems, is not blocked by an invalid config, and does not migrate the config.

## Keep a folder in the backup

Add the folder to **Ignored paths** in **Scan Locations**, or to [`ignore_paths`](#configuration) in the configuration file. If a scan excluded the folder, the next scan returns it to the backup. If you added the folder yourself, also remove it from **Exclusions**.

If you only remove the exclusion, in **Exclusions** or with `veiled remove` or `veiled reset`, the folder returns to the backup, but the next scan excludes it again when its name, a rule, or git still matches it.

## What a scan excludes

A scan searches your home folder, or the folders in `search_paths`. It excludes a folder when at least one of these is true:

- [git ignores the folder](#git-ignored-folders)
- the folder has a [known name](#known-names), confirmed by a sibling when the name requires one
- a [custom rule](#custom-rules) matches the folder
- you added the folder yourself

Veiled sets the Time Machine exclusion attribute on each folder and tracks it in a local registry, so you can list, review, or reset the exclusions at any time.

### Git-ignored folders

Veiled reads the `.gitignore` of each repository it finds, and excludes every folder that git ignores there. A directory with a `.git` directory or a `.git` file is a repository, so the `.gitignore` of worktrees and submodules is read too.

Only folders are excluded this way. A single file that git ignores, such as `.env`, stays in the backup unless it is inside an excluded folder.

### Known names

Some names are artifacts on their own and are excluded by name: `node_modules`, `.next`, `.nuxt`, `.turbo`, `.cache`, `.vite`, `.vercel`, `.output`, `.parcel-cache`, `.nyc_output`, `.venv`, `__pycache__`, `.mypy_cache`, `.pytest_cache`, `.gradle`, `Pods`, `.build`, and `.idea`.

Other names, such as `build` and `vendor`, can also hold real data. The name search excludes them only when at least one accepted sibling, a file or directory, exists in the same parent folder.

| Folder | Accepted siblings |
| --- | --- |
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

### Home folder protections

These apply to every installation whose scan reaches the home folder:

- Hidden directories directly under the home folder, such as `~/.nvm`, `~/.vscode`, and `~/.cache`, are skipped. One is processed when it, or a path inside it, is in `search_paths`.
- A path in `extra_exclusions` is excluded even inside a hidden directory.
- When the home folder itself is a git repository, its `.gitignore` is not applied. The name search still applies, and repositories inside the home folder use their own `.gitignore`.

### Time Machine disks

A disk that stores Time Machine backups is skipped, whether it is in `search_paths` or inside a folder listed there, such as `/Volumes`. If a Mac OS Extended backup disk also holds projects, list the projects folder.

## What a scan returns to the backup

A scan can also return an excluded folder to the backup and remove it from the registry. A path in `extra_exclusions` is never returned this way.

A folder returns when `ignore_paths` covers it, in one of these ways:

- The folder, or a folder above it, is in `ignore_paths`. A folder above it does not count when a path in `search_paths` lies between the two or is the excluded folder itself.
- The folder is excluded only because git ignores it, and it contains another git-ignored folder that is in `ignore_paths`.

A folder also returns when all of these are true:

- its name is `tmp`, `.tmp`, or one that requires a sibling
- git does not ignore it, or the repository is the home folder itself
- no built-in or custom rule confirms it

The output of `veiled run` shows how many folders returned, and `--verbose` shows each path. If git fails, or the attribute cannot be removed, the exclusion stays and a later scan tries again.

## Configuration

The dashboard changes the configuration for you. Veiled stores it as JSON in `~/.config/veiled/core/config.json`, and writes the file when it saves a setting or imports an older config. Without this file, Veiled uses the default values.

```json
{
  "search_paths": ["~"],
  "extra_exclusions": [],
  "ignore_paths": ["~/.Trash", "~/Library", "~/Downloads", "~/Music", "~/Movies", "~/Pictures"],
  "config_version": 2,
  "rules": [
    { "name": "generated", "siblings": ["codegen.yml"] }
  ]
}
```

| Key | In the dashboard | Purpose | Default |
| --- | --- | --- | --- |
| `search_paths` | **Scan Locations** | Directories to scan for projects | `["~"]`, the home folder |
| `ignore_paths` | **Scan Locations** | Paths to skip during scans | The list in the example |
| `extra_exclusions` | **Exclusions** | Directories to exclude beyond the ones a scan finds | `[]` |
| `rules` | **Rules** | [Custom rules](#custom-rules) | None |
| `config_version` | | Marks a config that needs no [migration](#migration) | |

A folder in `ignore_paths` stays in the backup, even when its name matches or git ignores it. A path in `extra_exclusions` is still excluded. A folder found by its name, such as `vendor`, is excluded or kept as a whole: listing a folder inside it has no effect, so list the folder itself.

A missing key or an empty file uses the default values. With an invalid config file, `run`, `add`, `remove`, and `reset` stop with an error and change no files or exclusions.

### Custom rules

Each entry in `rules` adds a folder name to the names Veiled looks for.

- `name` is the folder name.
- `siblings` is optional. It lists files or directories that confirm the folder, and `*` works as a wildcard. One match in the same parent folder is enough. The dashboard calls them **Required items**.
- A rule without `siblings`, or with an empty list, excludes by name alone.
- Rules that repeat a name add up their siblings. If one of them has no siblings, the name alone decides.
- `tmp` and `.tmp` can be used, because they are not on the built-in list.

A rule is invalid when the name is missing, empty, contains a slash, or is already on the built-in list, when a value has the wrong type, or when the rule has an unknown field. An invalid rule makes the config invalid.

### Migration

The default scope used to be `~/Projects` and `~/Developer`. Veiled migrates a config that has no `config_version`, without a message. `veiled run --dry-run` applies the migration only to its preview.

- A `search_paths` with exactly those two folders, in any order, becomes `["~"]`. If one of them is a symbolic link to a place outside the home folder, it stays in the list next to `~`.
- When the scope migrates and `ignore_paths` is present, `~/Music`, `~/Movies`, and `~/Pictures` are added to it.
- A config without the `search_paths` key is treated the same way.
- Any other list, including an empty one, stays as it is.

Every migrated config receives `config_version` 2 and is not migrated again. If the file cannot be written, `run` stops with an error and does not scan.

Older versions stored the config in `~/.config/veiled/config.toml` or `config.json`. Veiled imports that file once, writes `core/config.json`, and removes the old file. Comments and unknown keys are not carried over.
