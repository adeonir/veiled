use console::style;

use crate::daemon;

pub fn execute() -> Result<(), Box<dyn std::error::Error>> {
    if !daemon::is_registered() {
        println!("{}", style("Daemon is not running.").dim());
        return Ok(());
    }

    daemon::unregister()?;

    println!("{}", style("Daemon deactivated.").yellow().bold());

    Ok(())
}
