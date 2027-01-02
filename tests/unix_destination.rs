//! Behavior against the L02 Linux fixture: requirements 1, 2, 3, 4, 5, 7, and 8,
//! design D-01, D-03, D-11, D-14, D-15, D-16, D-17, D-18, and D-20, and default key selection.
//! Every run of the CLI uses a home in the work directory and must leave no
//! `ssh-copy-id.*` scratch directory in its `.ssh`.
//!
//! Each test starts its own container from the `ssh-copy-id-l02:local` image on a
//! free loopback port. Build the image first and run these tests explicitly:
//!
//! ```text
//! docker build -t ssh-copy-id-l02:local tests/environments/linux
//! cargo test --test unix_destination -- --ignored --test-threads=1
//! ```

mod common;

use common::{
    Agent, Fixture, keygen, public_entry, public_line, text, wait_with_deadline, without_agent,
};
use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Output, Stdio};
use std::time::Duration;

const COPY_ID_TIMEOUT: Duration = Duration::from_secs(60);

impl Fixture {
    fn copy_id(&self, key: &Path, user: &str, extra: &[&str]) -> Output {
        self.copy_id_answering(&self.password, key, user, extra)
    }

    /// Runs the CLI with an askpass program that answers `password` and `HOME` and
    /// `USERPROFILE` set to an empty home in the work directory, and fails the
    /// test when the run takes longer than `COPY_ID_TIMEOUT` or leaves a scratch
    /// directory behind in that home's `.ssh`.
    fn copy_id_answering(&self, password: &str, key: &Path, user: &str, extra: &[&str]) -> Output {
        let home = self.work.join("client-home");
        fs::create_dir_all(home.join(".ssh")).unwrap();
        let output = self.run_copy_id(&home, password, key, user, extra);
        let left = scratch_entries(&home);
        assert!(left.is_empty(), "scratch directories left: {left:?}");
        output
    }

    fn run_copy_id(
        &self,
        home: &Path,
        password: &str,
        key: &Path,
        user: &str,
        extra: &[&str],
    ) -> Output {
        let mut args: Vec<String> = vec!["-i".into(), key.display().to_string()];
        args.extend(self.base_ssh_args());
        args.extend(extra.iter().map(|s| s.to_string()));
        args.push(format!("{user}@127.0.0.1"));
        let child = without_agent(&mut Command::new(env!("CARGO_BIN_EXE_ssh-copy-id")))
            .args(&args)
            .env("HOME", home)
            .env("USERPROFILE", home)
            .env("SSH_ASKPASS", self.askpass(password))
            .env("SSH_ASKPASS_REQUIRE", "force")
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .unwrap();
        wait_with_deadline(child, COPY_ID_TIMEOUT)
    }

    /// Runs the CLI as `copy_id` does, with `identity` in place of `-i <key>`,
    /// `HOME` and `USERPROFILE` set to `home`, and `SSH_AUTH_SOCK` set to `agent` or no agent reachable, and
    /// fails the test when a scratch directory remains in `home/.ssh`.
    fn copy_id_from_home(
        &self,
        home: &Path,
        agent: Option<&Path>,
        identity: &[&str],
        user: &str,
    ) -> Output {
        let mut args: Vec<String> = identity.iter().map(|s| s.to_string()).collect();
        args.extend(self.base_ssh_args());
        args.push(format!("{user}@127.0.0.1"));
        let mut command = Command::new(env!("CARGO_BIN_EXE_ssh-copy-id"));
        command
            .args(&args)
            .env("HOME", home)
            .env("USERPROFILE", home)
            .env("SSH_ASKPASS", self.askpass(&self.password))
            .env("SSH_ASKPASS_REQUIRE", "force")
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped());
        match agent {
            Some(socket) => command.env("SSH_AUTH_SOCK", socket),
            None => without_agent(&mut command),
        };
        let output = wait_with_deadline(command.spawn().unwrap(), COPY_ID_TIMEOUT);
        let left = scratch_entries(home);
        assert!(left.is_empty(), "scratch directories left: {left:?}");
        output
    }

    /// Creates a local home directory in the work directory whose `.ssh` holds
    /// the default key `id_ed25519`, and returns the home and that key.
    fn home_with_default_key(&self) -> (PathBuf, PathBuf) {
        let home = self.work.join("home");
        fs::create_dir_all(home.join(".ssh")).unwrap();
        let key = keygen(&home.join(".ssh"), "id_ed25519", "default@test");
        (home, key)
    }

    /// Starts a container whose `/home/pwuser/.ssh` is a 16 KiB tmpfs.
    fn start_with_small_ssh_directory() -> Fixture {
        let fixture = Fixture::start_with(&["--tmpfs", "/home/pwuser/.ssh:size=16k,mode=0700"]);
        let owned = fixture.exec_as_root("chown pwuser:pwuser /home/pwuser/.ssh");
        assert!(owned.status.success(), "{}", text(&owned.stderr));
        fixture
    }

    /// Writes pwuser's `authorized_keys` as one line ending `room` bytes before a
    /// page boundary, takes every other page of the tmpfs, and returns the file.
    fn fill_ssh_directory_leaving(&self, room: usize) -> String {
        let fill = self.exec(
            "pwuser",
            &format!(
                r#"umask 077 && page=$(getconf PAGESIZE) \
            && {{ head -c $((page - {room} - 1)) /dev/zero | tr '\0' x; printf '\n'; }} > .ssh/authorized_keys \
            && {{ dd if=/dev/zero of=.ssh/filler bs=1024 2>/dev/null; true; }} \
            && [ "$(df -P .ssh | awk 'NR == 2 {{ print $4 }}')" = 0 ]"#
            ),
        );
        assert!(fill.status.success(), "{}", text(&fill.stderr));
        self.read_as_root("/home/pwuser/.ssh/authorized_keys")
    }
}

/// The names in `home/.ssh` that start with `ssh-copy-id.`.
fn scratch_entries(home: &Path) -> Vec<String> {
    fs::read_dir(home.join(".ssh"))
        .unwrap()
        .map(|entry| entry.unwrap().file_name().to_string_lossy().into_owned())
        .filter(|name| name.starts_with("ssh-copy-id."))
        .collect()
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i1_requirement_2_installs_into_a_missing_file_and_the_key_logs_in() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &[]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert!(text(&run.stdout).contains("Number of key(s) added: 1"));
    assert_eq!(fixture.authorized_keys("pwuser"), public_entry(&key));
    assert_eq!(fixture.mode("pwuser", ".ssh"), "700");
    assert_eq!(fixture.mode("pwuser", ".ssh/authorized_keys"), "600");
    assert!(fixture.logs_in_with(&key, "pwuser"));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i2_requirement_1_a_second_run_adds_nothing() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    assert_eq!(fixture.copy_id(&key, "pwuser", &[]).status.code(), Some(0));
    let again = fixture.copy_id(&key, "pwuser", &[]);
    assert_eq!(again.status.code(), Some(0), "{}", text(&again.stderr));
    assert!(text(&again.stderr).contains("All keys were skipped"));
    assert_eq!(fixture.authorized_keys("pwuser"), public_entry(&key));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i3_requirement_1_success_with_another_key_is_not_taken_as_installed() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let control = format!("IdentityFile={}", fixture.control.display());
    let run = fixture.copy_id(&key, "keyuser", &["-o", &control]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert!(
        fixture
            .authorized_keys("keyuser")
            .contains(&public_line(&key))
    );
    assert!(fixture.logs_in_with(&key, "keyuser"));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i4_requirement_2_appends_after_a_missing_final_newline() {
    let fixture = Fixture::start();
    let setup = fixture.exec(
        "pwuser",
        "umask 077 && mkdir -p .ssh && printf 'existing' > .ssh/authorized_keys",
    );
    assert!(setup.status.success());
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &[]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert_eq!(
        fixture.authorized_keys("pwuser"),
        format!("existing\n{}", public_entry(&key))
    );
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i5_requirement_3_an_unwritable_file_is_kept_and_reported() {
    let fixture = Fixture::start();
    let setup = fixture.exec(
        "pwuser",
        "umask 077 && mkdir -p .ssh && printf 'existing\\n' > .ssh/authorized_keys && chmod 400 .ssh/authorized_keys",
    );
    assert!(setup.status.success());
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &[]);
    assert_eq!(run.status.code(), Some(1), "{}", text(&run.stderr));
    assert_eq!(fixture.authorized_keys("pwuser"), "existing\n");
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i6_requirement_7_comments_with_spaces_quotes_japanese_and_format_text_are_data() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", r#"名前 it's "quoted" $HOME %s \t"#);
    let run = fixture.copy_id(&key, "pwuser", &[]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert_eq!(fixture.authorized_keys("pwuser"), public_entry(&key));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i7_requirement_8_a_host_key_mismatch_writes_nothing() {
    let fixture = Fixture::start();
    let other = keygen(&fixture.work, "fake_host", "fake");
    let host = format!("[127.0.0.1]:{}", fixture.port);
    fs::write(
        fixture.known_hosts(),
        format!("{host} {}\n", public_line(&other)),
    )
    .unwrap();
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &[]);
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(1), "{stderr}");
    assert!(stderr.contains("Host key verification failed"), "{stderr}");
    assert!(
        !stderr.contains("remain to be installed"),
        "the run must stop at the check, before the installation step: {stderr}"
    );
    assert_eq!(fixture.authorized_keys("pwuser"), "");
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i8_a_tcsh_login_shell_runs_the_installation_command() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "cshuser", &[]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert_eq!(fixture.authorized_keys("cshuser"), public_entry(&key));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i8b_a_fish_login_shell_is_taken_as_unix_like() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "fishuser", &[]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert_eq!(fixture.authorized_keys("fishuser"), public_entry(&key));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i9_requirement_2_an_empty_file_gets_no_leading_newline() {
    let fixture = Fixture::start();
    let setup = fixture.exec(
        "pwuser",
        "umask 077 && mkdir -p .ssh && : > .ssh/authorized_keys",
    );
    assert!(setup.status.success());
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &[]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert_eq!(fixture.authorized_keys("pwuser"), public_entry(&key));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i10_requirement_3_an_unreadable_file_is_not_written() {
    let fixture = Fixture::start();
    let setup = fixture.exec(
        "pwuser",
        "umask 077 && mkdir -p .ssh && printf 'existing' > .ssh/authorized_keys && chmod 200 .ssh/authorized_keys",
    );
    assert!(setup.status.success());
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &[]);
    assert_eq!(run.status.code(), Some(1), "{}", text(&run.stderr));
    assert_eq!(
        fixture.read_as_root("/home/pwuser/.ssh/authorized_keys"),
        "existing"
    );
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i11_requirement_8_a_failed_password_login_writes_nothing() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id_answering("wrong-password", &key, "pwuser", &[]);
    let stderr = text(&run.stderr);
    let stdout = text(&run.stdout);
    assert_eq!(run.status.code(), Some(1), "{stderr}");
    assert!(!stderr.contains("Number of key(s) added"), "{stderr}");
    assert!(!stdout.contains("Number of key(s) added"), "{stdout}");
    assert!(
        fixture
            .exec("pwuser", "test ! -e .ssh/authorized_keys")
            .status
            .success()
    );
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i12_requirement_7_key_paths_with_spaces_quotes_and_japanese_are_used_as_given() {
    let fixture = Fixture::start();
    let dir = fixture.work.join("dir 名前 'q'");
    fs::create_dir_all(&dir).unwrap();
    let key = keygen(&dir, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &[]);
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(0), "{stderr}");
    assert!(stderr.contains("the key authenticates"), "{stderr}");
    assert_eq!(fixture.authorized_keys("pwuser"), public_entry(&key));
    assert!(fixture.logs_in_with(&key, "pwuser"));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i13_d15_a_forced_tty_does_not_hang_the_installation() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &["-o", "RequestTTY=force"]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert_eq!(fixture.authorized_keys("pwuser"), public_entry(&key));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i14_d01_a_banner_forging_publickey_authentication_is_not_taken_as_installed() {
    let fixture = Fixture::start();
    let banner = fixture.read_as_root("/etc/ssh/emptyuser-banner");
    assert!(
        banner.contains(r#"Authenticated to 127.0.0.1 ([127.0.0.1]:22) using "publickey"."#),
        "{banner}"
    );
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "emptyuser", &[]);
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(0), "{stderr}");
    assert!(!stderr.contains("All keys were skipped"), "{stderr}");
    assert_eq!(fixture.authorized_keys("emptyuser"), public_entry(&key));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i15_d18_lines_are_trimmed_trailing_blanks_dropped_and_only_the_key_is_counted() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let line = public_line(&key);
    fs::write(
        key.with_extension("pub"),
        format!("# laptop\n\n  # indented\n\t\n{line}  \n\n\t\n"),
    )
    .unwrap();
    let run = fixture.copy_id(&key, "pwuser", &[]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert!(text(&run.stdout).contains("Number of key(s) added: 1\n"));
    assert_eq!(
        fixture.authorized_keys("pwuser"),
        format!("# laptop\n\n# indented\n\n{line}\n")
    );
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i16_d16_a_fifo_target_is_not_written_and_does_not_hang() {
    let fixture = Fixture::start();
    let setup = fixture.exec(
        "pwuser",
        "umask 077 && mkdir -p .ssh && mkfifo .ssh/authorized_keys",
    );
    assert!(setup.status.success());
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &[]);
    assert_eq!(run.status.code(), Some(1), "{}", text(&run.stderr));
    assert!(
        fixture
            .exec("pwuser", "test -p .ssh/authorized_keys")
            .status
            .success()
    );
}

/// The existing file ends 6 bytes before a page boundary and every other page of
/// the size-limited tmpfs is taken, so the key line is written in part and then
/// fails with ENOSPC.
#[test]
#[ignore = "needs the L02 fixture image"]
fn i17_d17_a_write_cut_short_by_a_full_filesystem_is_rolled_back() {
    let fixture = Fixture::start_with_small_ssh_directory();
    let before = fixture.fill_ssh_directory_leaving(6);
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &[]);
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(1), "{stderr}");
    assert!(stderr.contains("the key was not written to"), "{stderr}");
    assert_eq!(
        fixture.read_as_root("/home/pwuser/.ssh/authorized_keys"),
        before
    );
}

/// The comment line fits in the 32 bytes left before the page boundary and the
/// key line does not, so the comment is rolled back with the key that failed.
#[test]
#[ignore = "needs the L02 fixture image"]
fn i18_d17_a_comment_line_is_rolled_back_with_the_key_that_failed() {
    let fixture = Fixture::start_with_small_ssh_directory();
    let before = fixture.fill_ssh_directory_leaving(32);
    let key = keygen(&fixture.work, "new", "new@test");
    let line = public_line(&key);
    assert!(line.len() + 1 > 32 - "# note\n".len());
    fs::write(key.with_extension("pub"), format!("# note\n{line}\n")).unwrap();
    let run = fixture.copy_id(&key, "pwuser", &[]);
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(1), "{stderr}");
    assert!(stderr.contains("the key was not written to"), "{stderr}");
    assert_eq!(
        fixture.read_as_root("/home/pwuser/.ssh/authorized_keys"),
        before
    );
}

/// The key's options make every session it opens exit 1, so the check that finds
/// it installed sees ssh fail after authenticating with it.
#[test]
#[ignore = "needs the L02 fixture image"]
fn i19_d01_a_key_whose_command_exits_nonzero_is_found_installed() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let line = format!("command=\"exit 1\" {}", public_line(&key));
    fs::write(key.with_extension("pub"), format!("{line}\n")).unwrap();
    let first = fixture.copy_id(&key, "pwuser", &[]);
    assert_eq!(first.status.code(), Some(0), "{}", text(&first.stderr));
    assert!(text(&first.stdout).contains("Number of key(s) added: 1\n"));
    let again = fixture.copy_id(&key, "pwuser", &[]);
    let stderr = text(&again.stderr);
    assert_eq!(again.status.code(), Some(0), "{stderr}");
    assert!(stderr.contains("All keys were skipped"), "{stderr}");
    assert_eq!(fixture.authorized_keys("pwuser"), format!("{line}\n"));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i20_without_identity_or_agent_the_default_key_file_is_installed() {
    let fixture = Fixture::start();
    let (home, key) = fixture.home_with_default_key();
    let run = fixture.copy_id_from_home(&home, None, &[], "pwuser");
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(0), "{stderr}");
    assert!(
        stderr.contains(&format!(
            "Source of key(s) to be installed: \"{}.pub\"",
            key.display()
        )),
        "{stderr}"
    );
    assert!(
        text(&run.stdout).contains("Now try logging into the machine, with: \"ssh -p "),
        "{}",
        text(&run.stdout)
    );
    assert_eq!(fixture.authorized_keys("pwuser"), public_entry(&key));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i21_identity_without_a_file_installs_the_default_key_file() {
    let fixture = Fixture::start();
    let (home, key) = fixture.home_with_default_key();
    let run = fixture.copy_id_from_home(&home, None, &["-i"], "pwuser");
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(0), "{stderr}");
    assert!(
        text(&run.stdout).contains(&format!(
            "Now try logging into the machine, with: \"ssh -i {} -p ",
            key.display()
        )),
        "{}",
        text(&run.stdout)
    );
    assert_eq!(fixture.authorized_keys("pwuser"), public_entry(&key));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i22_d20_agent_keys_are_checked_alone_and_only_the_missing_one_is_appended() {
    let fixture = Fixture::start();
    let (home, default_key) = fixture.home_with_default_key();
    let installed = keygen(&fixture.work, "installed", "installed@test");
    let missing = keygen(&fixture.work, "missing", "missing@test");
    let agent = Agent::start(&fixture.work);
    agent.add(&installed);
    agent.add(&missing);
    let setup = fixture.exec(
        "pwuser",
        &format!(
            "umask 077 && mkdir -p .ssh && printf '%s\n' '{}' > .ssh/authorized_keys",
            public_line(&installed)
        ),
    );
    assert!(setup.status.success(), "{}", text(&setup.stderr));
    let run = fixture.copy_id_from_home(&home, Some(&agent.socket), &[], "pwuser");
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(0), "{stderr}");
    assert!(
        stderr.contains("Source of key(s) to be installed: ssh-add -L\n"),
        "{stderr}"
    );
    assert!(
        stderr.contains("INFO: 1 key(s) remain to be installed"),
        "{stderr}"
    );
    assert!(
        stderr
            .contains("key 2 from ssh-add -L: the key authenticates: it is installed and verified"),
        "{stderr}"
    );
    assert!(text(&run.stdout).contains("Number of key(s) added: 1\n"));
    assert_eq!(
        fixture.authorized_keys("pwuser"),
        format!("{}\n{}\n", public_line(&installed), public_line(&missing))
    );
    assert!(
        !fixture
            .authorized_keys("pwuser")
            .contains(&public_line(&default_key))
    );
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i23_requirement_5_force_before_identity_installs_from_the_public_key_alone() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let held = key.with_extension("held");
    fs::rename(&key, &held).unwrap();
    let home = fixture.work.join("home");
    fs::create_dir_all(home.join(".ssh")).unwrap();
    let public = key.with_extension("pub").display().to_string();
    let run = fixture.copy_id_from_home(&home, None, &["-f", "-i", &public], "pwuser");
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(0), "{stderr}");
    assert!(!stderr.contains("attempting to log in"), "{stderr}");
    assert!(text(&run.stdout).contains("Number of key(s) added: 1"));
    assert_eq!(fixture.authorized_keys("pwuser"), public_entry(&key));
    fs::rename(&held, &key).unwrap();
    assert!(fixture.logs_in_with(&key, "pwuser"));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i24_requirement_5_force_after_identity_appends_an_installed_key_again() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    assert_eq!(fixture.copy_id(&key, "pwuser", &[]).status.code(), Some(0));
    let again = fixture.copy_id(&key, "pwuser", &["-f"]);
    assert_eq!(again.status.code(), Some(0), "{}", text(&again.stderr));
    assert!(text(&again.stdout).contains("Number of key(s) added: 1"));
    assert_eq!(
        fixture.authorized_keys("pwuser"),
        public_entry(&key).repeat(2)
    );
}

/// The lines of upstream's dry-run list around `lines`.
fn dry_run_list(lines: &str) -> String {
    format!("=-=-=-=-=-=-=-=\nWould have added the following key(s):\n\n{lines}=-=-=-=-=-=-=-=\n")
}

impl Fixture {
    /// The number of connections sshd has logged since the container started.
    fn connections_logged(&self) -> usize {
        let logs = common::command("docker", &["logs", &self.container]);
        text(&logs.stderr)
            .lines()
            .chain(text(&logs.stdout).lines())
            .filter(|line| line.contains("Connection from "))
            .count()
    }

    /// The bytes, permission bits, and modification and change times of
    /// pwuser's `.ssh` and `authorized_keys`, read as root.
    fn key_file_state(&self) -> String {
        let state = self.exec_as_root(
            "cd /home/pwuser && stat -c '%n %a %Y %Z' .ssh .ssh/authorized_keys && od -c .ssh/authorized_keys",
        );
        assert!(state.status.success(), "{}", text(&state.stderr));
        text(&state.stdout)
    }
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i25_requirement_4_dry_run_checks_lists_the_key_and_creates_nothing() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &["-n"]);
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(0), "{stderr}");
    assert!(stderr.contains("attempting to log in"), "{stderr}");
    assert!(
        stderr.contains("1 key(s) remain to be installed"),
        "{stderr}"
    );
    assert_eq!(text(&run.stdout), dry_run_list(&public_entry(&key)));
    assert!(
        fixture.exec("pwuser", "test ! -e .ssh").status.success(),
        "the dry run created .ssh"
    );
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i26_requirement_4_dry_run_leaves_an_existing_file_and_its_modes_unchanged() {
    let fixture = Fixture::start();
    let setup = fixture.exec(
        "pwuser",
        "mkdir -p .ssh && chmod 755 .ssh && printf 'existing' > .ssh/authorized_keys && chmod 644 .ssh/authorized_keys",
    );
    assert!(setup.status.success(), "{}", text(&setup.stderr));
    let before = fixture.key_file_state();
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &["-n"]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert!(text(&run.stdout).contains("Would have added the following key(s):"));
    assert_eq!(fixture.key_file_state(), before);
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i27_requirement_4_dry_run_skips_an_installed_key_as_without_it() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    assert_eq!(fixture.copy_id(&key, "pwuser", &[]).status.code(), Some(0));
    let before = fixture.key_file_state();
    let run = fixture.copy_id(&key, "pwuser", &["-n"]);
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(0), "{stderr}");
    assert!(stderr.contains("All keys were skipped"), "{stderr}");
    assert_eq!(text(&run.stdout), "");
    assert_eq!(fixture.key_file_state(), before);
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i28_requirement_4_dry_run_with_force_makes_no_connection() {
    let fixture = Fixture::start();
    let setup = fixture.exec(
        "pwuser",
        "umask 077 && mkdir -p .ssh && printf 'existing\n' > .ssh/authorized_keys",
    );
    assert!(setup.status.success(), "{}", text(&setup.stderr));
    let before = fixture.key_file_state();
    let connections = fixture.connections_logged();
    assert!(connections > 0, "sshd logs no connections to count");
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &["-n", "-f"]);
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(0), "{stderr}");
    assert!(!stderr.contains("attempting to log in"), "{stderr}");
    assert_eq!(text(&run.stdout), dry_run_list(&public_entry(&key)));
    assert_eq!(fixture.connections_logged(), connections);
    assert_eq!(fixture.key_file_state(), before);
}

impl Fixture {
    /// The octal permission bits, owner and group of `path`, read as root.
    fn stat_as_root(&self, path: &str) -> String {
        let state = self.exec_as_root(&format!("stat -c '%a %U %G' {path}"));
        assert!(state.status.success(), "{}", text(&state.stderr));
        text(&state.stdout).trim().to_string()
    }
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i29_target_relative_to_home_in_a_new_directory_is_created_private() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &["-t", "keys dir/my keys"]);
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(0), "{stderr}");
    assert!(text(&run.stdout).contains("Number of key(s) added: 1"));
    assert_eq!(
        fixture.read_as_root("/home/pwuser/keys dir/my keys"),
        public_entry(&key)
    );
    assert_eq!(fixture.mode("pwuser", "'keys dir'"), "700");
    assert_eq!(fixture.mode("pwuser", "'keys dir/my keys'"), "600");
    assert!(
        fixture
            .exec("pwuser", "test ! -e .ssh/authorized_keys")
            .status
            .success()
    );
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i30_d03_target_in_an_existing_shared_directory_leaves_its_mode_unchanged() {
    let fixture = Fixture::start();
    let setup = fixture.exec_as_root("install -d -m 775 -o root -g pwuser /srv/shared");
    assert!(setup.status.success(), "{}", text(&setup.stderr));
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &["-t", "/srv/shared/keys"]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert_eq!(fixture.read_as_root("/srv/shared/keys"), public_entry(&key));
    assert_eq!(fixture.stat_as_root("/srv/shared"), "775 root pwuser");
    assert_eq!(
        fixture.stat_as_root("/srv/shared/keys"),
        "600 pwuser pwuser"
    );
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i31_d11_target_with_a_quote_and_an_exclamation_mark_is_data_under_tcsh() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let target = "keys/it's here!";
    let run = fixture.copy_id(&key, "cshuser", &["-t", target]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert_eq!(
        fixture.read_as_root("/home/cshuser/keys/it's here!"),
        public_entry(&key)
    );
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i32_d03_target_in_a_directory_without_write_access_is_reported_and_left_unchanged() {
    let fixture = Fixture::start();
    let setup = fixture.exec_as_root("install -d -m 755 -o root -g root /srv/locked");
    assert!(setup.status.success(), "{}", text(&setup.stderr));
    let key = keygen(&fixture.work, "new", "new@test");
    let run = fixture.copy_id(&key, "pwuser", &["-t", "/srv/locked/keys"]);
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(1), "{stderr}");
    assert!(
        stderr.contains("ssh-copy-id: ERROR: the key was not written to /srv/locked/keys\n"),
        "{stderr}"
    );
    assert!(
        fixture
            .exec_as_root("test ! -e /srv/locked/keys")
            .status
            .success()
    );
    assert_eq!(fixture.stat_as_root("/srv/locked"), "755 root root");
}

/// mfauser must authenticate with a public key and then a password, so the
/// check's probe sees the key accepted with partial success and exits 255.
#[test]
#[ignore = "needs the L02 fixture image"]
fn i33_d01_a_key_accepted_with_partial_success_is_skipped() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let setup = fixture.exec(
        "mfauser",
        &format!(
            "umask 077 && mkdir -p .ssh && printf '%s\n' '{}' > .ssh/authorized_keys",
            public_line(&key)
        ),
    );
    assert!(setup.status.success(), "{}", text(&setup.stderr));
    let run = fixture.copy_id(&key, "mfauser", &[]);
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(0), "{stderr}");
    assert!(stderr.contains("All keys were skipped"), "{stderr}");
    assert_eq!(
        fixture.authorized_keys("mfauser"),
        format!("{}\n", public_line(&key))
    );
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i34_d14_trace_prints_the_client_commands_and_the_remote_script() {
    let fixture = Fixture::start();
    for user in ["pwuser", "cshuser"] {
        let key = keygen(&fixture.work, &format!("traced-{user}"), "traced@test");
        let run = fixture.copy_id(&key, user, &["-x"]);
        let stderr = text(&run.stderr);
        assert_eq!(run.status.code(), Some(0), "{stderr}");
        assert!(text(&run.stdout).contains("Number of key(s) added: 1"));
        assert_eq!(
            fixture.read_as_root(&format!("/home/{user}/.ssh/authorized_keys")),
            public_entry(&key)
        );
        let client: Vec<&str> = stderr
            .lines()
            .filter(|line| line.starts_with("+ ssh "))
            .collect();
        assert_eq!(client.len(), 6, "{stderr}");
        assert_eq!(client[0], "+ ssh -V", "{stderr}");
        assert!(
            client[3].ends_with(" 'echo ssh-copy-id-probe:%OS%:$home'"),
            "{stderr}"
        );
        assert!(client[4].contains(r"exec sh -c '\''set -x; "), "{stderr}");
        assert!(stderr.contains("\n+ umask 077\n"), "{stderr}");
    }
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i35_a_crlf_key_file_is_sent_as_given_and_the_key_logs_in() {
    let fixture = Fixture::start();
    let key = keygen(&fixture.work, "new", "new@test");
    let line = public_line(&key);
    fs::write(key.with_extension("pub"), format!("{line}\r\n")).unwrap();
    let run = fixture.copy_id(&key, "pwuser", &[]);
    assert_eq!(run.status.code(), Some(0), "{}", text(&run.stderr));
    assert!(text(&run.stdout).contains("Number of key(s) added: 1\n"));
    assert_eq!(fixture.authorized_keys("pwuser"), format!("{line}\r\n"));
    assert!(fixture.logs_in_with(&key, "pwuser"));
}

#[test]
#[ignore = "needs the L02 fixture image"]
fn i36_a_target_file_named_dash_gets_every_agent_key_after_a_missing_final_newline() {
    let fixture = Fixture::start();
    let (home, _) = fixture.home_with_default_key();
    let first = keygen(&fixture.work, "first", "first@test");
    let second = keygen(&fixture.work, "second", "second@test");
    let agent = Agent::start(&fixture.work);
    agent.add(&first);
    agent.add(&second);
    let setup = fixture.exec("pwuser", "printf 'existing' > ./-");
    assert!(setup.status.success());
    let run = fixture.copy_id_from_home(&home, Some(&agent.socket), &["-t", "-"], "pwuser");
    let stderr = text(&run.stderr);
    assert_eq!(run.status.code(), Some(0), "{stderr}");
    assert!(text(&run.stdout).contains("Number of key(s) added: 2\n"));
    assert_eq!(
        fixture.read_as_root("/home/pwuser/-"),
        format!(
            "existing\n{}\n{}\n",
            public_line(&first),
            public_line(&second)
        )
    );
}
