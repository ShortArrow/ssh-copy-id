//! An argument that is not valid Unicode is refused before anything runs: the
//! run names the argument with its escape on stderr and exits with status 1.

use std::ffi::OsString;
use std::process::Command;

/// `a` followed by what no Unicode text holds: a lone surrogate on Windows,
/// the byte 0xFF elsewhere.
fn not_unicode_argument() -> OsString {
    #[cfg(windows)]
    {
        use std::os::windows::ffi::OsStringExt;
        OsString::from_wide(&[0x61, 0xD800])
    }
    #[cfg(unix)]
    {
        use std::os::unix::ffi::OsStringExt;
        OsString::from_vec(vec![0x61, 0xFF])
    }
}

#[test]
fn n01_an_argument_that_is_not_unicode_is_named_and_the_run_exits_1() {
    let output = Command::new(env!("CARGO_BIN_EXE_ssh-copy-id"))
        .arg("-n")
        .arg(not_unicode_argument())
        .arg("user@host")
        .output()
        .unwrap();
    let stderr = String::from_utf8_lossy(&output.stderr);
    let escape = if cfg!(windows) {
        r"a\u{d800}"
    } else {
        r"a\xFF"
    };
    assert_eq!(output.status.code(), Some(1), "{stderr}");
    assert!(output.stdout.is_empty());
    assert!(
        stderr.starts_with("ssh-copy-id: ERROR: argument is not valid Unicode: "),
        "{stderr}"
    );
    assert!(stderr.contains(escape), "{stderr}");
}
