//! A key file given with `-i` is read whatever its name: the arguments reach the
//! program as the operating system gave them.

use std::ffi::OsString;
use std::fs;
use std::path::PathBuf;
use std::process::{Command, Output};

const PUBLIC_KEY: &str =
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGq3Zk3mF0bq4m8v5v7rYh9n0o1y2x3w4v5u6t7s8r9q user@example";

/// An empty directory under the system temporary directory, named for this test.
fn work_directory(name: &str) -> PathBuf {
    let dir = std::env::temp_dir().join(format!("ssh-copy-id-{name}-{}", std::process::id()));
    let _ = fs::remove_dir_all(&dir);
    fs::create_dir_all(&dir).unwrap();
    dir
}

/// Writes `PUBLIC_KEY` to `<stem>.pub` and lists the key `-i <stem>` selects
/// without connecting anywhere.
fn list_key_given_with_i(stem: &PathBuf) -> Output {
    let mut public = stem.clone().into_os_string();
    public.push(".pub");
    fs::write(PathBuf::from(public), format!("{PUBLIC_KEY}\n")).unwrap();
    let home = std::env::temp_dir().join(format!("ssh-copy-id-home-{}", std::process::id()));
    fs::create_dir_all(home.join(".ssh")).unwrap();
    Command::new(env!("CARGO_BIN_EXE_ssh-copy-id"))
        .env("HOME", &home)
        .env("USERPROFILE", &home)
        .arg("-f")
        .arg("-n")
        .arg("-i")
        .arg(OsString::from(stem))
        .arg("user@host")
        .output()
        .unwrap()
}

#[test]
fn o00_a_key_path_that_is_ascii_is_read_when_it_is_given_with_i() {
    let dir = work_directory("o00");
    let output = list_key_given_with_i(&dir.join("k"));
    let stdout = String::from_utf8_lossy(&output.stdout);
    let stderr = String::from_utf8_lossy(&output.stderr);
    let _ = fs::remove_dir_all(&dir);
    assert_eq!(output.status.code(), Some(0), "{stderr}");
    assert!(stdout.contains(PUBLIC_KEY), "{stdout}");
}

/// macOS file systems refuse a name that is not valid UTF-8, so the key file
/// cannot exist there.
#[cfg(all(unix, not(target_os = "macos")))]
#[test]
fn o01_a_key_path_that_is_not_utf8_is_read_when_it_is_given_with_i() {
    use std::os::unix::ffi::{OsStrExt, OsStringExt};
    let dir = work_directory("o01");
    let mut name = dir.as_os_str().as_bytes().to_vec();
    name.extend_from_slice(b"/k\xFF");
    let output = list_key_given_with_i(&PathBuf::from(OsString::from_vec(name)));
    let stdout = String::from_utf8_lossy(&output.stdout);
    let stderr = String::from_utf8_lossy(&output.stderr);
    let _ = fs::remove_dir_all(&dir);
    assert_eq!(output.status.code(), Some(0), "{stderr}");
    assert!(stdout.contains(PUBLIC_KEY), "{stdout}");
}
