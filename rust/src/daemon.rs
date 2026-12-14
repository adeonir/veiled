use std::path::PathBuf;
use std::process::{Command, Stdio};

use objc2::rc::Retained;
use objc2_foundation::{NSBundle, NSError, NSInteger, NSString};
use objc2_service_management::{SMAppService, SMAppServiceErrorDomain, SMAppServiceStatus};

/// The `kSMErrorJobNotFound` code the framework reports for an already unregistered job.
const JOB_NOT_FOUND: NSInteger = 6;

const PLIST_NAME: &str = "com.veiled.agent.plist";

/// The registration state the framework reports for the agent.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ServiceState {
    Registered,
    RequiresApproval,
    NotRegistered,
}

fn service() -> Retained<SMAppService> {
    // SAFETY: plain ObjC class method; the name is a valid `NSString`.
    unsafe { SMAppService::agentServiceWithPlistName(&NSString::from_str(PLIST_NAME)) }
}

fn bundle_file(relative: &str) -> Option<PathBuf> {
    let bundle = NSBundle::mainBundle();
    let url = bundle.bundleURL();
    let path = url.path()?.to_string();
    Some(PathBuf::from(path).join(relative))
}

/// The plist inside the bundle that the registration uses.
pub fn plist_path() -> Option<PathBuf> {
    bundle_file(&format!("Contents/Library/LaunchAgents/{PLIST_NAME}"))
}

/// The CLI inside the bundle that the plist runs.
pub fn program_path() -> Option<PathBuf> {
    bundle_file("Contents/MacOS/veiled")
}

/// The registration state the framework reports for the agent.
pub fn state() -> ServiceState {
    // SAFETY: plain ObjC property read on a handle this process owns.
    match unsafe { service().status() } {
        SMAppServiceStatus::Enabled => ServiceState::Registered,
        SMAppServiceStatus::RequiresApproval => ServiceState::RequiresApproval,
        _ => ServiceState::NotRegistered,
    }
}

/// Whether the service has a registration, eligible to run or awaiting approval.
pub fn is_registered() -> bool {
    state() != ServiceState::NotRegistered
}

fn error_description(error: &NSError) -> String {
    error.localizedDescription().to_string()
}

fn is_service_error(error: &NSError, code: NSInteger) -> bool {
    // SAFETY: reading a static exported by the framework.
    let domain = unsafe { SMAppServiceErrorDomain };
    error.code() == code && error.domain().to_string() == domain.to_string()
}

/// Registers the agent so launchd runs it on the schedule the bundled plist defines. The plist
/// must be inside the running bundle; without it the framework refuses the registration.
pub fn register() -> Result<(), Box<dyn std::error::Error>> {
    remove_legacy_agent();
    // SAFETY: plain ObjC call; the returned NSError is a managed handle.
    unsafe { service().registerAndReturnError() }.map_err(|error| {
        format!(
            "failed to register the agent: {}",
            error_description(&error)
        )
        .into()
    })
}

/// Removes the launchctl-based agent the released versions installed under the user's
/// `LaunchAgents` directory: the job is booted out and its plist file deleted, so the
/// `SMAppService` registration stays the only scheduling source. A missing legacy job,
/// or a launchctl that refuses to boot it out, is not an error.
pub fn remove_legacy_agent() {
    let Some(home) = std::env::var_os("HOME") else {
        return;
    };
    let legacy_plist = PathBuf::from(home)
        .join("Library/LaunchAgents")
        .join(PLIST_NAME);
    if !legacy_plist.is_file() {
        return;
    }
    // SAFETY: plain libc call for the user identifier launchctl scopes the job to.
    let target = format!("gui/{}/{}", unsafe { libc::getuid() }, "com.veiled.agent");
    let _ = Command::new("launchctl")
        .args(["bootout", &target])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
    let _ = std::fs::remove_file(legacy_plist);
}

/// Unregisters the agent so launchd stops scheduling it. A registration that is already gone
/// clears nothing and succeeds.
pub fn unregister() -> Result<(), Box<dyn std::error::Error>> {
    remove_legacy_agent();
    // SAFETY: plain ObjC call; the returned NSError is a managed handle.
    let result = unsafe { service().unregisterAndReturnError() };
    match result {
        Ok(()) => Ok(()),
        Err(error) if is_service_error(&error, JOB_NOT_FOUND) => Ok(()),
        Err(error) => Err(format!(
            "failed to unregister the agent: {}",
            error_description(&error)
        )
        .into()),
    }
}

/// Launches the program once, detached from the schedule: the initial scan after the
/// registration, so an activation with an empty registry does not wait for the next 3 a.m.
pub fn launch_program(arguments: &[&str]) -> Result<(), Box<dyn std::error::Error>> {
    let program = program_path()
        .filter(|path| path.is_file())
        .ok_or("the agent program is not in the bundle")?;
    Command::new(program)
        .args(arguments)
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()?;
    Ok(())
}

/// Unregisters and registers the agent again, so a replaced bundle takes over the scheduling.
/// Returns `false` when nothing was registered.
pub fn restart() -> Result<bool, Box<dyn std::error::Error>> {
    remove_legacy_agent();
    if !is_registered() {
        return Ok(false);
    }

    unregister()?;
    register()?;

    Ok(true)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn plist_path_is_inside_the_bundle_contents() {
        let path = plist_path().unwrap();
        assert!(path.ends_with("Contents/Library/LaunchAgents/com.veiled.agent.plist"));
    }

    #[test]
    fn program_path_is_inside_the_bundle_contents() {
        let path = program_path().unwrap();
        assert!(path.ends_with("Contents/MacOS/veiled"));
    }

    #[test]
    fn state_queries_the_framework_without_a_registration() {
        assert_eq!(state(), ServiceState::NotRegistered);
    }
}
