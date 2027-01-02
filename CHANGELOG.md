# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Entries name the [differences from upstream](docs/compatibility.md) they add or change.

## [Unreleased]

### Fixed

- Fixed recognition of the post-quantum certificate types
  `ssh-mldsa44-ed25519-cert` (OpenSSH 10.6) and `ssh-mldsa87-p384-cert`
  (OpenSSH 10.7), so they are
  installed without checking whether the key is already installed, like other
  certificates
- Fixed `-t -` on Unix destinations: `tail` could take the name `-` as stdin,
  and now reads the target file through redirection. With a non-empty file,
  keys after the first input line were neither written nor reported, and a key
  could be joined to an unterminated last line. After a failed write, the
  rollback could remove a line another process had added or, if the file was
  absent or empty, leave a partly written key and lose the report of later
  keys. Other dash-prefixed filenames were unaffected.

### Changed

- The license texts are two files, `LICENSE-MIT` and `LICENSE-APACHE`, in place
  of one `LICENSE` that held both, so that GitHub detects the license. The
  Apache-2.0 text is now the official one: the old copy lacked "reasonable and
  customary use in" in section 6 and said "Support" where the official text
  says "Additional Liability" in the title and the last sentence of section 9.
  The crate and the release archive carry both files. The license stays
  `MIT OR Apache-2.0`.

## [0.1.3] - 2026-12-05

### Changed

- On a Windows destination, a `-t` path starting with two separators, each `\`
  or `/`, such as `//server/share/keys`, is used as given, as one starting with
  `\\` is; one starting with `//` got nothing written.

### Fixed

- On a Windows destination, a read-only key file is reported `failed`, with the
  key not written, instead of as a write whose partial line could not be
  removed; the file was never changed.
- A key file whose path holds `%`, such as one under `keys 100%b`, is checked
  and verified as that file: the path reaches `ssh -i` with each `%` doubled
  (D-26). Windows OpenSSH stopped on it with `percent_dollar_expand: failed`, so
  the check could not tell whether the key was installed and installed it
  anyway.

### Security

- Every `ssh` run passes `--` before the destination, so a destination starting
  with `-`, such as `-oProxyCommand=…` after `ssh-copy-id --`, is no longer read
  as an `ssh` option that runs a local command (D-25). The `-x` trace shows the
  `--`.

## [0.1.2] - 2026-10-25

### Added

- `-t target_path` works on a Windows destination. A path that is not fully
  qualified is relative to the profile, and no variable in it is expanded; a
  path whose meaning depends on the current drive, such as `\keys` or
  `C:keys`, or that holds a character Windows does not allow, gets nothing
  written. Missing parent directories are created and keep the ACL they
  inherit; a key file the run creates is created with no inherited entries
  and full control for SYSTEM, Administrators, and the account unless it is an
  administrator, so an administrator can name another account's file; an
  existing one keeps its ACL. With `-t`, an administrator's keys go to the
  named file, so `-t .ssh\authorized_keys` serves a host whose `sshd_config`
  has administrators use their own profile's `authorized_keys` (D-11).

### Changed

- When the server still rejects a key written to the shared
  `administrators_authorized_keys`, the warning asks to check that the
  server's `AuthorizedKeysFile` setting reads that file for administrators, as
  the default `Match Group administrators` block does, as well as its
  permissions (D-06).
- A shared `administrators_authorized_keys` the run creates gets its ACL as
  it is created rather than just after.

## [0.1.1] - 2026-10-23

### Added

- Keys are installed for an account in a Windows host's Administrators group,
  in the shared `administrators_authorized_keys` under `%ProgramData%\ssh`. The
  run says before writing that every administrator account shares the file. A
  missing file is created with full control for Administrators and SYSTEM only
  and no inherited entries; an existing file keeps its ACL.

### Changed

- The Windows installation script travels on stdin ahead of the keys, read by a
  short fixed `-EncodedCommand` loader, so the command line no longer grows with
  the script (O-03).

### Fixed

- An installation on a Windows host no longer hangs when the key lines exceed
  about 4 KB, as many agent keys or a key file with long comment lines can: the
  input now ends with a NUL byte, so the script no longer waits for an end of
  input that sshd may not deliver.
- Installations on a Windows host that run at the same time no longer overwrite
  each other's lines; each line is appended through a handle that can only
  append.

## [0.1.0] - 2026-10-22

### Added

- Keys are installed for a standard Windows user, in `.ssh\authorized_keys`
  under the profile, through a Windows PowerShell script sent as one
  `-EncodedCommand` line that `cmd.exe`, Windows PowerShell and `pwsh` default
  shells pass alike (O-03). New directories and files keep the ACL they inherit
  (O-02). Comment lines, the added newline, the rollback of a failed write and
  the reported outcome are as on a Unix-like host (D-17). An account in the
  Administrators group, whose keys go to the shared
  `administrators_authorized_keys`, gets nothing written yet, and `-t` on a
  Windows destination stops before writing. `-x` prints the client's commands
  but does not trace the Windows script. PowerShell in ConstrainedLanguage
  mode is not supported: the run ends without a result and writes nothing.
- `--target-os unix|windows` names the destination's shell family instead of
  detecting it (D-12).

### Changed

- Before the first write, one more connection runs a probe that tells a
  Windows shell from any other (D-12). A reply that is not a Windows one is
  taken as Unix-like, as upstream takes every destination; a probe that ends
  with status 255, as after a wrong password, stops naming that status. A
  destination that asks for a password asks once more. `-n` and a run whose
  keys are all installed make no such connection.

## [0.0.2] - 2026-10-12

### Added

- Without `-i`, and with `-i` not followed by a file, the most recently
  modified `~/.ssh/id*.pub` other than a `*-cert.pub` is installed, as
  upstream selects it; its private key must exist. When there is none, the run
  stops with upstream's `No identities found` or `no ID file found`. The login
  hint names the key only when `-i` was given, as upstream's does.
- Without `-i`, the keys `ssh-add -L` lists are installed, also when
  `SSH_AUTH_SOCK` is unset, so the Windows OpenSSH agent is used when its
  `ssh-add` comes first on `PATH` (D-20); when it lists
  none or fails, the default key file is used. Each agent key is checked alone
  from a one-line public key file in the scratch directory, the keys not yet
  installed are appended in one run, and each written key is verified (D-06).
- A file-less `-i` followed only by a readable file containing `ssh` is
  reported as a missing hostname with upstream's `-i --` suggestion.
- `-f` installs every selected key without the installed-key check or the
  verification, so a key already installed is appended again. As upstream's,
  `-f` before `-i`, or without `-i`, does not need the private key file, while
  `-f` after `-i` still does and the login hint names it. Private key input, a
  leading byte order mark, malformed lines and a key file with several keys are
  still handled as without `-f` (D-04, D-07, D-10, D-21). As upstream's, the
  login hint after `-f -i` names `-i` without the private key.
- `-n` lists the keys that would be installed, in upstream's "Would have added
  the following key(s):" block, and exits 0 without the installation
  connection, writing nothing on the remote side. The installed-key check still
  runs, so keys already installed are skipped as without `-n`; with `-f` no
  connection is made and every selected key is listed. The list holds the lines
  that would be sent, comment and blank lines included (D-18).
- `-t target_path` installs into the given file on a Unix-like host, relative
  to the home directory unless absolute. Missing parent directories are created
  under `umask 077` and existing ones keep their modes, as upstream's. The path
  reaches the remote script as the first line of its input, never inside the
  command, so quotes, `!` and CR in it are data under any login shell, and a
  path containing LF is rejected before anything runs (D-11). The OpenWrt
  target applies only without `-t` (D-22). `-n` and `-f` work with it as
  without it. When the server still rejects the key afterwards, the warning
  asks to check that the server's `AuthorizedKeysFile` setting reads the file,
  as well as its permissions (D-06).
- `-x` prints each `ssh` and `ssh-add` command to stderr before running it, as
  a `+ ` line with the arguments quoted as bash's `set -x` quotes them, except
  that a control character or a lone quote is single-quoted; standard input is
  not printed (D-14). As upstream's, the installation script starts with
  `set -x`, so the destination's shell traces it to stderr. `-n`, `-f` and
  `-t` work with it as without it.

### Changed

- Key lines are sent with their line endings as given: a CR before the LF, or
  at the end of the input, stays in the line, since every sshd tested accepts
  it. CRLF line endings are no longer normalized, and D-05 is removed. A CR
  elsewhere in a line is still rejected (D-10), and a single CR at the end of a
  line is not part of it when telling a comment or blank line from a key, here
  and in the remote script (D-18).
- On a destination whose BusyBox has no `od`, such as OpenWrt, the installation
  no longer inserts a blank line before the key: whether the target ends with
  a newline is read from `tail -c 1`, as upstream reads it. The check before
  removing a partial write compares the bytes with `hexdump` where `od` is
  absent; when neither exists, the partial write is left in place and reported
  `uncertain` (D-17).
- Under `-f` the key lines are sent as given, without removing spaces and
  tabs around them, as upstream reads them with `$(cat …)`.
- Messages follow the pinned upstream `ssh-copy-id` where the behavior is
  shared: the login hint leaves the `-i` and `-p` values unquoted, a key file
  that cannot be opened is reported with the reason, the skipped-keys warning
  has upstream's blank lines, a host key or connection failure relays `ssh`'s
  own messages, a missing destination prints only the usage, an unknown option prints
  `illegal option -- <letter>`, and an option without its value prints
  `option requires an argument -- <letter>` before the usage.
- A missing private key file and the warning that every key was skipped now
  end with upstream's hint to use `-f`.
- When `ssh` ends before the installation script reports anything, the extra
  line saying nothing was written if authentication failed is a recorded
  difference (D-19).
- A selected key file holding more than one key is still rejected before
  anything is sent, now with the rule it breaks: the file must hold the one
  public key of its private key (D-21).
- A key the server accepts with partial success, asking for a further method
  such as a password, counts as installed when no other identity could have
  been offered, in the check and in the verification; with other candidates
  the check is inconclusive and the key is installed (D-01).
- When `ssh` reports an identity it could not load, as Windows OpenSSH reports
  a private key whose ACL is too open, the installed-key check and the
  verification are inconclusive and print that line, instead of counting the
  key as not installed or as rejected by the server. The key is still
  appended, as upstream appends it (D-01).
- On Haiku the default target is `.ssh/authorized_keys`, as anywhere else,
  instead of upstream's `config/settings/ssh/authorized_keys` (D-24).

### Fixed

- The `ssh-copy-id.exe` in the release archive runs on Windows without the
  Visual C++ runtime installed: the C runtime is linked statically. The 0.0.1
  executable exits at once with status 0xC0000135 when `VCRUNTIME140.dll` is
  missing.
- Run without a console, as from an sshd session on Windows, the run no longer
  hangs: `ssh` and `ssh-add` get files in a new directory under `~/.ssh` as
  their standard streams instead of pipes, which Windows OpenSSH 9.5p2 can fail
  to exit on. No other temporary directory is used. When this
  CLI's stderr is not a terminal, the installation connection's messages
  appear once it ends.
- Started in a console without a window, as an IDE task or a CI runner starts
  a process with `CREATE_NO_WINDOW`, the run no longer waits at a password
  prompt nobody can answer: such a console counts as no console, so `ssh` runs
  with `BatchMode=yes` unless `SSH_ASKPASS` is set.

## [0.0.1] - 2026-10-04

### Added

- Install one explicitly selected public key (`-i FILE`) on a Unix-like host, with
  `-p`, `-o`, and `-F` passed to `ssh`. A leading `~/` or `~\` in `-i` is expanded, the
  matching private key must exist, and a repeated `-i` is an error. The default
  target follows upstream, including the OpenWrt and Haiku locations.
- The key is checked first and skipped only when it alone authenticated with
  `publickey`, as recorded first in the client's own log, also when a
  `command=` option makes the check exit nonzero; a check that ends with status
  255 is never taken as installed, since a server's disconnect text reaches that
  log. Success with another configured identity, an identity named
  with a `%` token, or the `none` method is not taken as installed (D-01). The
  key is verified after writing (D-06).
- Reject private key material (D-04), CRLF line endings are normalized (D-05), a
  leading byte order mark is removed (D-07), and malformed lines are rejected
  (D-10) before anything is sent.
- The remote command is one line, so a csh or tcsh login shell runs it. A
  target that is not a regular file, or a non-empty one that cannot be read, is
  reported and left unchanged (D-16), and a failed write is removed again
  (D-17).
- Lines of the key file are trimmed and trailing blank lines dropped as upstream
  does; `#` comment lines and blank lines are appended, and only key lines are
  counted (D-18).
- Every connection uses `-a -x`, as upstream does, so a configured
  `ForwardAgent` or `ForwardX11` does not reach the destination.
- The installation runs without a terminal, so `RequestTTY=force` in the
  configuration cannot leave it waiting (D-15).
- Warn when the `ssh` client version has not been tested; an unknown check
  result is reported instead of guessed (D-13). Tested clients:
  `OpenSSH_for_Windows_9.5p2`, Git for Windows `OpenSSH_10.0p2`, and Ubuntu
  24.04's `OpenSSH_9.6p1`.
- Without a console or `SSH_ASKPASS`, `ssh` runs with `BatchMode=yes` and fails
  at once instead of waiting for a password. Ctrl-C ends `ssh` first; the CLI
  then reports what happened and stops with status 1.
- Messages name the target path the remote side reported.
