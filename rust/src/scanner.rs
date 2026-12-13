use std::collections::{HashMap, HashSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::thread;

use console::style;

use crate::builtins;
use crate::config::{Config, Rule};
use crate::verbose;

pub fn scan(config: &Config, on_found: &dyn Fn(usize)) -> Vec<PathBuf> {
    let candidates = collect_paths(config, on_found);

    if verbose() && candidates.is_empty() {
        eprintln!(
            "{} scan found no paths to evaluate",
            style("verbose:").dim()
        );
    }

    candidates
}

fn collect_paths(config: &Config, on_found: &dyn Fn(usize)) -> Vec<PathBuf> {
    let mut paths: HashSet<PathBuf> = traverse(
        &config.search_paths,
        &config.ignore_paths,
        &config.rules,
        on_found,
    )
    .into_iter()
    .collect();

    for extra in &config.extra_exclusions {
        let path = PathBuf::from(extra);
        if path.is_dir() {
            paths.insert(path);
        }
    }

    let mut results: Vec<PathBuf> = paths.into_iter().collect();
    results.sort();
    results
}

pub fn parse_git_ignored(repo_path: &Path, output: &str) -> Vec<PathBuf> {
    let mut paths = HashSet::new();

    for entry in output.split('\0') {
        let entry = entry.trim();
        if entry.is_empty() {
            continue;
        }

        let Some(dir) = entry.strip_suffix('/') else {
            continue;
        };
        paths.insert(repo_path.join(dir));
    }

    paths.into_iter().collect()
}

pub fn scan_git_repo(repo_path: &Path) -> Vec<PathBuf> {
    git_ignored(repo_path).unwrap_or_else(|e| {
        if verbose() {
            eprintln!("{} {e}", style("verbose:").dim());
        }
        vec![]
    })
}

/// The folders that git ignores in a repository.
fn git_ignored(repo_path: &Path) -> Result<Vec<PathBuf>, String> {
    let output = Command::new("git")
        .arg("-C")
        .arg(repo_path)
        .args([
            "ls-files",
            "--ignored",
            "--others",
            "--exclude-standard",
            "--directory",
            "-z",
        ])
        .output()
        .map_err(|e| format!("git command failed in {}: {e}", repo_path.display()))?;

    if !output.status.success() {
        let stderr = String::from_utf8_lossy(&output.stderr);
        return Err(format!(
            "git ls-files failed in {}: {}",
            repo_path.display(),
            stderr.trim()
        ));
    }

    let stdout = String::from_utf8_lossy(&output.stdout);
    Ok(parse_git_ignored(repo_path, &stdout))
}

/// The managed paths that the scan would no longer confirm: a name that needs a
/// sibling, or `tmp` and `.tmp`, with no sibling, no extra exclusion, and no
/// git rule behind it. A path that cannot be evaluated is not listed.
pub fn unconfirmed(paths: &[String], config: &Config) -> Vec<PathBuf> {
    let extra: HashSet<&Path> = config.extra_exclusions.iter().map(Path::new).collect();
    let home = dirs::home_dir();
    let mut repos = HashMap::new();

    paths
        .iter()
        .map(PathBuf::from)
        .filter(|path| !extra.contains(path.as_path()) && lacks_sibling(path, &config.rules))
        .filter(|path| {
            let repo = path
                .ancestors()
                .skip(1)
                .find(|dir| dir.join(".git").exists());
            // The home repository's .gitignore is not applied, as in the scan.
            let Some(repo) = repo.filter(|repo| home.as_deref() != Some(*repo)) else {
                return true;
            };
            repos
                .entry(repo.to_path_buf())
                .or_insert_with(|| {
                    git_ignored(repo)
                        .inspect_err(|e| {
                            if verbose() {
                                eprintln!("{} {e}", style("verbose:").dim());
                            }
                        })
                        .ok()
                })
                .as_ref()
                .is_some_and(|ignored| !ignored.iter().any(|dir| path.starts_with(dir)))
        })
        .collect()
}

/// Whether the name of `path` needs a sibling that its parent folder does not have.
fn lacks_sibling(path: &Path, rules: &[Rule]) -> bool {
    let (Some(name), Some(parent)) = (path.file_name().and_then(|n| n.to_str()), path.parent())
    else {
        return false;
    };
    // `tmp` and `.tmp` left the list, so only a custom rule can confirm them.
    let siblings = match builtins::siblings_for(name, rules) {
        Some(siblings) if !siblings.is_empty() => siblings,
        None if name == "tmp" || name == ".tmp" => Vec::new(),
        _ => return false,
    };
    let Ok(entries) = fs::read_dir(parent) else {
        return false;
    };
    let names: Vec<String> = entries
        .flatten()
        .map(|entry| entry.file_name().to_string_lossy().into_owned())
        .collect();
    // No accepted sibling means nothing confirms, unlike an empty list in a rule.
    siblings.is_empty() || !builtins::is_confirmed(&siblings, &names)
}

pub fn traverse(
    search_paths: &[String],
    ignore_paths: &[String],
    rules: &[Rule],
    on_found: &dyn Fn(usize),
) -> Vec<PathBuf> {
    let ignore_set: HashSet<PathBuf> = ignore_paths.iter().map(PathBuf::from).collect();
    let mut results = Vec::new();
    let mut git_repos = Vec::new();
    let mut refused = Vec::new();
    let home = dirs::home_dir();
    let mut stack: Vec<PathBuf> = search_paths.iter().map(PathBuf::from).collect();

    while let Some(dir) = stack.pop() {
        if !dir.is_dir() {
            if verbose() {
                eprintln!(
                    "{} skipping non-existent path: {}",
                    style("verbose:").dim(),
                    dir.display()
                );
            }
            continue;
        }

        if ignore_set.contains(&dir) {
            continue;
        }

        // A dotfiles repository ignores personal data, so its .gitignore is not applied.
        if home.as_ref() != Some(&dir) && dir.join(".git").exists() {
            git_repos.push(dir.clone());
        }

        let Ok(entries) = fs::read_dir(&dir) else {
            if verbose() {
                eprintln!(
                    "{} cannot read directory: {}",
                    style("verbose:").dim(),
                    dir.display()
                );
            }
            continue;
        };

        let entries: Vec<fs::DirEntry> = entries.flatten().collect();
        let names: Vec<String> = entries
            .iter()
            .map(|entry| entry.file_name().to_string_lossy().into_owned())
            .collect();

        for (entry, name) in entries.iter().zip(&names) {
            let Ok(ft) = entry.file_type() else {
                continue;
            };
            if !ft.is_dir() || ft.is_symlink() {
                continue;
            }
            let path = entry.path();
            if home.as_ref() == Some(&dir) && is_unlisted_hidden(&path, search_paths) {
                continue;
            }
            match builtins::siblings_for(name, rules) {
                Some(siblings) if builtins::is_confirmed(&siblings, &names) => {
                    results.push(path);
                    on_found(results.len());
                }
                Some(siblings) => {
                    refused.push((path.clone(), siblings));
                    stack.push(path);
                }
                None => stack.push(path),
            }
        }
    }

    let chunk_size = (git_repos.len() / 8).max(1);
    let chunks: Vec<Vec<PathBuf>> = git_repos
        .chunks(chunk_size)
        .map(<[PathBuf]>::to_vec)
        .collect();

    let handles: Vec<_> = chunks
        .into_iter()
        .map(|chunk| {
            thread::spawn(move || {
                chunk
                    .iter()
                    .flat_map(|repo| scan_git_repo(repo))
                    .collect::<Vec<_>>()
            })
        })
        .collect();

    let mut git_ignored = Vec::new();
    for handle in handles {
        if let Ok(paths) = handle.join() {
            git_ignored.extend(paths);
            on_found(results.len() + git_ignored.len());
        }
    }
    results.extend(git_ignored.iter().cloned());

    settle_refused(&refused, &git_ignored, &mut results);

    results
}

/// A refused folder that git ignores is excluded after all, so nothing inside it
/// is listed on its own. The others are reported.
fn settle_refused(
    refused: &[(PathBuf, Vec<&str>)],
    git_ignored: &[PathBuf],
    results: &mut Vec<PathBuf>,
) {
    for (dir, siblings) in refused {
        if git_ignored.iter().any(|ignored| dir.starts_with(ignored)) {
            results.retain(|path| path == dir || !path.starts_with(dir));
        } else if verbose() {
            eprintln!(
                "{} refused {}: expected a sibling named {}",
                style("verbose:").dim(),
                dir.display(),
                siblings.join(", ")
            );
        }
    }
}

/// A hidden directory is walked only when a search path is it or lies inside it.
fn is_unlisted_hidden(dir: &Path, search_paths: &[String]) -> bool {
    dir.file_name()
        .is_some_and(|name| name.as_encoded_bytes().starts_with(b"."))
        && !search_paths
            .iter()
            .any(|search| Path::new(search).starts_with(dir))
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::TempDir;

    #[test]
    fn parse_git_ignored_extracts_directory_entries() {
        let repo = Path::new("/Users/dev/project");
        let output = "node_modules/\0target/\0";

        let results = parse_git_ignored(repo, output);

        assert_eq!(results.len(), 2);
        assert!(results.contains(&repo.join("node_modules")));
        assert!(results.contains(&repo.join("target")));
    }

    #[test]
    fn parse_git_ignored_skips_files() {
        let repo = Path::new("/Users/dev/project");
        let output = "node_modules/\0.env\0dist/\0debug.log\0";

        let results = parse_git_ignored(repo, output);

        assert_eq!(results.len(), 2);
        assert!(results.contains(&repo.join("node_modules")));
        assert!(results.contains(&repo.join("dist")));
        assert!(!results.contains(&repo.join(".env")));
        assert!(!results.contains(&repo.join("debug.log")));
    }

    #[test]
    fn parse_git_ignored_handles_empty_output() {
        let repo = Path::new("/Users/dev/project");
        let results = parse_git_ignored(repo, "");

        assert_eq!(results, [] as [PathBuf; 0]);
    }

    #[test]
    fn parse_git_ignored_deduplicates_same_dir() {
        let repo = Path::new("/Users/dev/project");
        let output = "target/\0target/\0";

        let results = parse_git_ignored(repo, output);

        assert_eq!(results.len(), 1);
        assert!(results.contains(&repo.join("target")));
    }

    #[test]
    fn parse_git_ignored_only_includes_directories() {
        let repo = Path::new("/Users/dev/project");
        let output = "playwright-report/\0coverage/\0node_modules/\0.env\0secrets.json\0";

        let results = parse_git_ignored(repo, output);

        assert_eq!(results.len(), 3);
        assert!(results.contains(&repo.join("playwright-report")));
        assert!(results.contains(&repo.join("coverage")));
        assert!(results.contains(&repo.join("node_modules")));
    }

    #[test]
    fn parse_git_ignored_handles_nested_dirs_in_monorepo() {
        let repo = Path::new("/Users/dev/monorepo");
        let output = "packages/api/node_modules/\0apps/web/.next/\0apps/web/dist/\0";

        let results = parse_git_ignored(repo, output);

        assert_eq!(results.len(), 3);
        assert!(results.contains(&repo.join("packages/api/node_modules")));
        assert!(results.contains(&repo.join("apps/web/.next")));
        assert!(results.contains(&repo.join("apps/web/dist")));
    }

    #[test]
    fn parse_git_ignored_strips_trailing_slash_from_dirs() {
        let repo = Path::new("/Users/dev/project");
        let output = "node_modules/\0target/\0";

        let results = parse_git_ignored(repo, output);

        assert!(results.contains(&repo.join("node_modules")));
        assert!(results.contains(&repo.join("target")));
        assert!(!results.iter().any(|p| p.to_string_lossy().ends_with('/')));
    }

    #[test]
    fn scan_git_repo_finds_ignored_dirs() {
        let dir = TempDir::new().unwrap();
        let repo = dir.path();

        Command::new("git").arg("init").arg(repo).output().unwrap();
        fs::write(
            repo.join(".gitignore"),
            "node_modules/\ntarget/\nplaywright-report/\n.env\n*.log\n",
        )
        .unwrap();
        fs::create_dir(repo.join("node_modules")).unwrap();
        fs::write(repo.join("node_modules/pkg.json"), "{}").unwrap();
        fs::create_dir(repo.join("target")).unwrap();
        fs::write(repo.join("target/output"), "bin").unwrap();
        fs::create_dir(repo.join("playwright-report")).unwrap();
        fs::write(repo.join("playwright-report/index.html"), "<html/>").unwrap();
        fs::write(repo.join(".env"), "SECRET=123").unwrap();
        fs::write(repo.join("debug.log"), "some log").unwrap();
        fs::create_dir(repo.join("src")).unwrap();
        fs::write(repo.join("src/main.rs"), "fn main() {}").unwrap();

        let results = scan_git_repo(repo);

        assert_eq!(results.len(), 3);
        assert!(results.contains(&repo.join("node_modules")));
        assert!(results.contains(&repo.join("target")));
        assert!(results.contains(&repo.join("playwright-report")));
        assert!(!results.contains(&repo.join(".env")));
        assert!(!results.contains(&repo.join("debug.log")));
    }

    #[test]
    fn scan_git_repo_returns_empty_for_non_git_dir() {
        let dir = TempDir::new().unwrap();
        let results = scan_git_repo(dir.path());

        assert_eq!(results, [] as [PathBuf; 0]);
    }

    #[test]
    fn traverse_finds_builtin_in_git_repo() {
        let dir = TempDir::new().unwrap();
        let repo = dir.path().join("project");
        fs::create_dir(&repo).unwrap();

        Command::new("git").arg("init").arg(&repo).output().unwrap();
        fs::write(repo.join(".gitignore"), "node_modules/\n").unwrap();
        fs::create_dir(repo.join("node_modules")).unwrap();
        fs::write(repo.join("node_modules/pkg.json"), "{}").unwrap();

        let results = traverse(
            &[dir.path().to_string_lossy().into_owned()],
            &[],
            &[],
            &|_| {},
        );

        assert!(results.iter().any(|p| p.ends_with("node_modules")));
    }

    #[test]
    fn traverse_finds_builtin_in_non_git_dir() {
        let dir = TempDir::new().unwrap();
        let project = dir.path().join("project");
        fs::create_dir(&project).unwrap();
        fs::create_dir(project.join("node_modules")).unwrap();

        let results = traverse(
            &[dir.path().to_string_lossy().into_owned()],
            &[],
            &[],
            &|_| {},
        );

        assert!(results.iter().any(|p| p.ends_with("node_modules")));
    }

    #[test]
    fn traverse_skips_ignore_paths() {
        let dir = TempDir::new().unwrap();
        let ignored = dir.path().join("ignored");
        fs::create_dir(&ignored).unwrap();
        fs::create_dir(ignored.join("node_modules")).unwrap();

        let results = traverse(
            &[dir.path().to_string_lossy().into_owned()],
            &[ignored.to_string_lossy().into_owned()],
            &[],
            &|_| {},
        );

        assert_eq!(results, [] as [PathBuf; 0]);
    }

    #[test]
    fn traverse_skips_nonexistent_search_path() {
        let results = traverse(&["/nonexistent/search/path".to_string()], &[], &[], &|_| {});

        assert_eq!(results, [] as [PathBuf; 0]);
    }

    #[cfg(unix)]
    #[test]
    fn traverse_skips_symlink_loops() {
        let dir = TempDir::new().unwrap();
        let project = dir.path().join("project");
        fs::create_dir(&project).unwrap();
        fs::create_dir(project.join("node_modules")).unwrap();

        std::os::unix::fs::symlink(&project, project.join("link")).unwrap();

        let results = traverse(
            &[dir.path().to_string_lossy().into_owned()],
            &[],
            &[],
            &|_| {},
        );

        assert_eq!(results.len(), 1);
        assert!(results[0].ends_with("node_modules"));
    }

    #[test]
    fn traverse_does_not_descend_into_builtin_dirs() {
        let dir = TempDir::new().unwrap();
        let project = dir.path().join("project");
        fs::create_dir(&project).unwrap();
        let nm = project.join("node_modules");
        fs::create_dir(&nm).unwrap();
        // nested builtin inside node_modules should not appear separately
        fs::create_dir(nm.join("target")).unwrap();

        let results = traverse(
            &[dir.path().to_string_lossy().into_owned()],
            &[],
            &[],
            &|_| {},
        );

        assert_eq!(results.len(), 1);
        assert!(results[0].ends_with("node_modules"));
    }

    fn test_config(
        search_paths: Vec<String>,
        ignore_paths: Vec<String>,
        extra_exclusions: Vec<String>,
    ) -> Config {
        Config {
            search_paths,
            ignore_paths,
            extra_exclusions,
            auto_update: false,
            version: None,
            rules: vec![],
        }
    }

    #[test]
    fn collect_paths_includes_traversed() {
        let dir = TempDir::new().unwrap();
        let project = dir.path().join("project");
        fs::create_dir(&project).unwrap();
        fs::create_dir(project.join("node_modules")).unwrap();

        let config = test_config(
            vec![dir.path().to_string_lossy().into_owned()],
            vec![],
            vec![],
        );

        let results = collect_paths(&config, &|_| {});

        assert!(results.iter().any(|p| p.ends_with("node_modules")));
    }

    #[test]
    fn collect_paths_includes_extra_exclusions() {
        let dir = TempDir::new().unwrap();
        let extra = dir.path().join("extra_cache");
        fs::create_dir(&extra).unwrap();

        let config = test_config(vec![], vec![], vec![extra.to_string_lossy().into_owned()]);

        let results = collect_paths(&config, &|_| {});

        assert_eq!(results.len(), 1);
        assert_eq!(results[0], extra);
    }

    #[test]
    fn collect_paths_skips_nonexistent_extra_exclusions() {
        let config = test_config(vec![], vec![], vec!["/nonexistent/extra/path".to_string()]);

        let results = collect_paths(&config, &|_| {});

        assert_eq!(results, [] as [PathBuf; 0]);
    }

    #[test]
    fn collect_paths_deduplicates_results() {
        let dir = TempDir::new().unwrap();
        let project = dir.path().join("project");
        fs::create_dir(&project).unwrap();
        let nm = project.join("node_modules");
        fs::create_dir(&nm).unwrap();

        let config = test_config(
            vec![dir.path().to_string_lossy().into_owned()],
            vec![],
            vec![nm.to_string_lossy().into_owned()],
        );

        let results = collect_paths(&config, &|_| {});

        assert_eq!(
            results
                .iter()
                .filter(|p| p.ends_with("node_modules"))
                .count(),
            1
        );
    }

    #[test]
    fn collect_paths_returns_sorted_results() {
        let dir = TempDir::new().unwrap();
        let project = dir.path().join("project");
        fs::create_dir(&project).unwrap();
        fs::create_dir(project.join("target")).unwrap();
        fs::create_dir(project.join("node_modules")).unwrap();
        fs::create_dir(project.join(".venv")).unwrap();

        let config = test_config(
            vec![dir.path().to_string_lossy().into_owned()],
            vec![],
            vec![],
        );

        let results = collect_paths(&config, &|_| {});
        let sorted: Vec<_> = {
            let mut s = results.clone();
            s.sort();
            s
        };

        assert_eq!(results, sorted);
    }
}
