use clap::{Parser, Subcommand};

#[derive(Debug, Parser)]
#[command(name = "veiled", version, about)]
pub struct Cli {
    #[arg(long, global = true)]
    pub verbose: bool,

    #[command(subcommand)]
    pub command: Commands,
}

#[derive(Debug, Subcommand)]
pub enum Commands {
    /// Install binary and activate daemon
    Start,
    /// Deactivate daemon and remove plist
    Stop,
    /// Run a scan manually
    Run {
        /// Show what would change without changing anything
        #[arg(long)]
        dry_run: bool,
    },
    /// List all paths excluded by veiled
    List,
    /// Remove all exclusions managed by veiled
    Reset {
        /// Skip confirmation prompt
        #[arg(long)]
        yes: bool,
    },
    /// Add a directory to the custom exclusion list
    Add {
        /// Path to exclude
        path: String,
    },
    /// Remove a directory from the exclusion list
    Remove {
        /// Path to restore
        path: String,
    },
    /// Show daemon state and exclusion stats
    Status {
        /// Recalculate saved space
        #[arg(long)]
        refresh: bool,
    },
    /// Update binary to the latest version
    Update,
}
