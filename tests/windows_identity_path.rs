//! A key file whose path holds `%` is used as given. OpenSSH expands `%` tokens
//! in an identity file path, and Windows OpenSSH does so before it connects, so
//! a path such as `keys 100%b\key` must reach it with each `%` escaped.
#![cfg(windows)]

use std::fs;
use std::process::Command;

/// Runs the CLI with `-i <dir>\key.pub` against a closed local port through
/// Windows OpenSSH, with a fresh home, and returns its stderr.
fn stderr_with_key_in(dir_name: &str, name: &str) -> String {
    let home = std::env::temp_dir().join(format!("windows-identity-{name}-{}", std::process::id()));
    let keys = home.join(dir_name);
    fs::create_dir_all(home.join(".ssh")).unwrap();
    fs::create_dir_all(&keys).unwrap();
    fs::write(keys.join("key"), "").unwrap();
    fs::write(
        keys.join("key.pub"),
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA== me@here\n",
    )
    .unwrap();
    let windir = std::env::var("WINDIR").unwrap();
    let path = format!(
        "{windir}\\System32\\OpenSSH;{}",
        std::env::var("PATH").unwrap_or_default()
    );
    let output = Command::new(env!("CARGO_BIN_EXE_ssh-copy-id"))
        .arg("-i")
        .arg(keys.join("key.pub"))
        .args([
            "-F",
            "none",
            "-p",
            "1",
            "-o",
            "ConnectTimeout=5",
            "-o",
            "IdentityAgent=none",
            "u@127.0.0.1",
        ])
        .env("PATH", path)
        .env("USERPROFILE", &home)
        .env_remove("SSH_ASKPASS")
        .env_remove("SSH_ASKPASS_REQUIRE")
        .output()
        .unwrap();
    fs::remove_dir_all(&home).unwrap();
    String::from_utf8_lossy(&output.stderr).into_owned()
}

#[test]
fn w03_a_percent_in_the_key_path_reaches_ssh_as_given() {
    let stderr = stderr_with_key_in("keys 100%b", "percent");
    assert!(!stderr.contains("percent_dollar_expand"), "{stderr}");
    assert!(
        !stderr.contains("could not tell whether the key"),
        "{stderr}"
    );
}

#[test]
fn w04_a_key_path_without_percent_fails_only_on_the_closed_port() {
    let stderr = stderr_with_key_in("keys", "plain");
    assert!(
        !stderr.contains("could not tell whether the key"),
        "{stderr}"
    );
}
