use console::style;

use crate::{daemon, registry};

pub fn execute() -> Result<(), Box<dyn std::error::Error>> {
    daemon::remove_legacy_agent();
    if daemon::is_registered() {
        println!("{}", style("Daemon is already running.").dim());
        return Ok(());
    }

    daemon::register()?;

    println!("{}", style("Daemon activated.").green().bold());

    let needs_scan = {
        let mut guard = registry::Registry::locked()?;
        let reg = guard.load()?;
        reg.list().is_empty()
    };

    if needs_scan {
        daemon::launch_program(&["run"])?;
    }

    Ok(())
}
