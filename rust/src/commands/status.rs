use std::time::Duration;

use console::style;
use indicatif::ProgressBar;

use crate::{config, daemon, disksize, registry};

pub fn execute(refresh: bool) -> Result<(), Box<dyn std::error::Error>> {
    print_diagnostics();

    let mut guard = registry::Registry::locked()?;
    let mut reg = guard.load()?;
    let count = reg.list().len();

    if count == 0 {
        println!("{}", style("No exclusions managed by veiled.").dim());
        return Ok(());
    }

    if refresh {
        let spinner = ProgressBar::new_spinner();
        spinner.set_message("Calculating saved space...");
        spinner.enable_steady_tick(Duration::from_millis(80));

        let total = disksize::calculate_total_size(reg.list());
        reg.saved_bytes = Some(total);
        guard.save(&reg)?;

        spinner.finish_and_clear();
    }

    let saved = reg
        .saved_bytes
        .map(|b| format!(" ({} saved)", disksize::format_size(b)));

    println!(
        "{} {} {} excluded by veiled{}",
        style(count).bold(),
        if count == 1 { "path" } else { "paths" },
        if count == 1 { "is" } else { "are" },
        saved.unwrap_or_default(),
    );

    Ok(())
}

fn print_diagnostics() {
    if daemon::plist_path().is_some_and(|path| path.exists()) {
        println!("{} {}", style("Plist:").bold(), style("installed").green());

        let loaded = match daemon::state() {
            daemon::ServiceState::Registered => style("registered").green(),
            daemon::ServiceState::RequiresApproval => style("requires approval").yellow(),
            daemon::ServiceState::NotRegistered => style("not registered").yellow(),
        };
        println!("{} {loaded}", style("Daemon:").bold());

        match daemon::program_path() {
            Some(path) => {
                let state = if path.is_file() {
                    style("found").green()
                } else {
                    style("missing").red()
                };
                println!("{} {state} {}", style("Binary:").bold(), path.display());
            }
            None => println!("{} {}", style("Binary:").bold(), style("unknown").red()),
        }
    } else {
        println!(
            "{} {}",
            style("Plist:").bold(),
            style("not installed").yellow()
        );
    }

    match config::check() {
        Ok(()) => println!("{} {}", style("Config:").bold(), style("valid").green()),
        Err(e) => {
            println!("{} {}", style("Config:").bold(), style("invalid").red());
            println!("{}", style(e).dim());
        }
    }
}
