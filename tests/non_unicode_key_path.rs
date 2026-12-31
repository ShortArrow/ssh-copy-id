//! A key file whose name is not valid UTF-8 is read like any other: the
//! arguments reach the program as the operating system gave them.

// macOS file systems refuse a name that is not valid UTF-8, so the key file cannot exist there.
#![cfg(all(unix, not(target_os = "macos")))]

use std::ffi::OsString;
use std::fs;
use std::os::unix::ffi::OsStringExt;
use std::path::PathBuf;
use std::process::Command;

const PUBLIC_KEY: &str = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGq3Zk3mF0bq4m8v5v7rYh9n0o1y2x3w4v5u6t7s8r9q user@example\n";

/// An empty directory under the system temporary directory, named for this test.
fn work_directory(name: &str) -> PathBuf {
    let dir = std::env::temp_dir().join(format!("ssh-copy-id-{name}-{}", std::process::id()));
    let _ = fs::remove_dir_all(&dir);
    fs::create_dir_all(&dir).unwrap();
    dir
}

#[test]
fn o01_a_key_path_that_is_not_utf8_is_read_when_it_is_given_with_i() {
    let dir = work_directory("o01");
    let mut stem = dir.clone().into_os_string().into_vec();
    stem.extend_from_slice(b"/k\xFF");
    let mut file = stem.clone();
    file.extend_from_slice(b".pub");
    fs::write(PathBuf::from(OsString::from_vec(file)), PUBLIC_KEY).unwrap();

    let output = Command::new(env!("CARGO_BIN_EXE_ssh-copy-id"))
        .arg("-f")
        .arg("-n")
        .arg("-i")
        .arg(OsString::from_vec(stem))
        .arg("user@host")
        .output()
        .unwrap();

    let stdout = String::from_utf8_lossy(&output.stdout);
    let stderr = String::from_utf8_lossy(&output.stderr);
    let _ = fs::remove_dir_all(&dir);
    assert_eq!(output.status.code(), Some(0), "{stderr}");
    assert!(stdout.contains(PUBLIC_KEY.trim_end()), "{stdout}");
}
