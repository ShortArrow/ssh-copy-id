//! Core of ssh-copy-id: pure functions shared by the CLI and its backends.

pub mod app;
pub mod cli_args;
pub mod default_key;
pub mod installed_check;
pub mod key_input;
mod os_bytes;
pub mod platform;
pub mod remote_script;
pub mod result_line;
pub mod shell_family;
pub mod ssh_process;
pub mod trace;
pub mod windows_script;
