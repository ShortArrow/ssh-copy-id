//! The write: detecting the destination's shell family, then sending the key
//! lines to the installation script for that family and reading its report.

use super::{
    Environment, NOTHING_WRITTEN, Ssh, Stop, TARGET, push_destination, run_ssh, stop,
    stop_if_interrupted,
};
use crate::cli_args::Invocation;
use crate::remote_script::{TargetPath, install_command, install_input};
use crate::result_line::{Outcome, parse_report};
use crate::shell_family::{self, PROBE_COMMAND, ShellFamily};
use crate::windows_script::{windows_install_command, windows_install_input};
use std::ffi::{OsStr, OsString};

const UNCONNECTED_FAMILY: &str =
    "ssh exited with status 255 before the shell family was detected; nothing was written";

/// What the installation script reported for a complete write.
pub(super) struct Written {
    /// The key lines it appended.
    pub(super) added: usize,
    /// The file it wrote, as it reported it.
    pub(super) target: String,
}

/// Where and how the installation connection writes.
pub(super) struct Install<'a> {
    /// The `-t` path, or `None` for the default target.
    pub(super) target: Option<&'a TargetPath>,
    /// The arguments every `ssh` run of the invocation shares.
    pub(super) common: &'a [OsString],
}

/// Detects the destination's shell family, then sends `text`, holding `sent`
/// key lines, to the installation script and
/// returns its report when every key was written; any other outcome stops the
/// run with what may have changed. A message names the target the script
/// reported, or the one asked for when it reported none.
pub(super) fn write_keys(
    ssh: &mut dyn Ssh,
    invocation: &Invocation,
    env: &Environment,
    install: &Install,
    text: &[u8],
    sent: usize,
) -> Result<Written, Stop> {
    let (command, input) = match detect_family(ssh, invocation, env, install.common)? {
        ShellFamily::UnixLike => (
            install_command(install.target, invocation.trace),
            install_input(install.target, text),
        ),
        ShellFamily::Windows => (
            windows_install_command(),
            windows_install_input(install.target, text),
        ),
    };
    let install_args = remote_command_args(install.common, &invocation.destination, command);
    let installed = run_ssh(ssh, &install_args, &input, false)?;
    if installed.status == Some(255) && !has_report_line(&installed.stdout) {
        return stop(
            "ssh exited with status 255 before the installation script reported \
                    anything; if authentication failed, nothing was written"
                .to_string(),
        );
    }
    let report = parse_report(&installed.stdout);
    let target = report
        .keys
        .first()
        .map(|key| String::from_utf8_lossy(&key.path).into_owned())
        .unwrap_or_else(|| {
            install
                .target
                .map_or(TARGET, TargetPath::as_str)
                .to_string()
        });
    let added = report
        .keys
        .iter()
        .filter(|k| k.status == crate::result_line::KeyStatus::Added)
        .count();
    if report.outcome != Outcome::Unknown && report.keys.len() != sent {
        return stop(format!(
            "the remote side reported {} key(s) for {sent} sent; {target} may or may not have changed",
            report.keys.len()
        ));
    }
    match report.outcome {
        Outcome::Installed => Ok(Written { added, target }),
        Outcome::Partial => stop(format!(
            "only {added} key(s) were written to {target} before the remote side failed"
        )),
        Outcome::Unchanged => stop(format!("the key was not written to {target}")),
        Outcome::Uncertain => stop(format!(
            "writing to {target} failed and the partial line could not be removed; check the file"
        )),
        Outcome::Unknown => stop(format!(
            "the connection ended without a result; {target} may or may not have changed"
        )),
    }
}

/// The family `--target-os` names, or else the one the reply to
/// `shell_family::PROBE_COMMAND` shows (D-12). The probe's stderr goes to the
/// user, as the installation's does. A reply without the line is Unix-like
/// unless `ssh` exited with status 255, the status of a failed connection or
/// login; that, an interrupt, or a failure to start `ssh` stops the run before
/// any write.
fn detect_family(
    ssh: &mut dyn Ssh,
    invocation: &Invocation,
    env: &Environment,
    common: &[OsString],
) -> Result<ShellFamily, Stop> {
    if let Some(family) = invocation.target_os {
        return Ok(family);
    }
    let args = remote_command_args(common, &invocation.destination, PROBE_COMMAND.to_string());
    let reply = run_ssh(ssh, &args, b"", false)?;
    stop_if_interrupted(env, NOTHING_WRITTEN)?;
    match shell_family::classify(&reply.stdout) {
        Some(family) => Ok(family),
        None if reply.status == Some(255) => stop(UNCONNECTED_FAMILY),
        None => Ok(ShellFamily::UnixLike),
    }
}

/// The arguments of a run that sends `command` to `destination` without a
/// terminal: `RequestTTY=no` before the shared `common` arguments, so the user's
/// `-o` cannot turn it back on for that run.
fn remote_command_args(common: &[OsString], destination: &OsStr, command: String) -> Vec<OsString> {
    let mut args = vec!["-o".into(), "RequestTTY=no".into()];
    args.extend(common.iter().cloned());
    push_destination(&mut args, destination);
    args.push(command.into());
    args
}

fn has_report_line(stdout: &[u8]) -> bool {
    String::from_utf8_lossy(stdout)
        .lines()
        .any(|line| line.starts_with("ssh-copy-id:"))
}
