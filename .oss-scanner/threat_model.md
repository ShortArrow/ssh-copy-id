# Threat model

## What this project does and where untrusted input enters
- `ssh-copy-id` installs SSH public keys in an account's authorized-keys file on a remote host. It is a command-line program the operator runs on their own machine, mainly Windows, and it also builds and runs on Linux and macOS. It has no listener, no service, no privileges of its own and no dependencies beyond the Rust standard library.
- It runs the system OpenSSH client (`ssh`, `ssh -G`, `ssh-add -L`) and sends the remote host a script on standard input: a `sh` script for a Unix destination, a PowerShell or `cmd` script for a Windows one. The script appends the keys and prints result lines that the command parses.
- Untrusted input, most important first:
  1. What the destination sends back: the result lines on standard output, the messages and banners on standard error, and the `ssh` log written with `-E`, which can hold text the server chose, such as a disconnect message. The destination may be hostile or compromised. It must not be able to make the command report a key as written, installed or verified when it is not, run anything locally, or make it write outside its scratch directory.
  2. The content of the public key input: key files, `ssh-add -L` output and the lines of a file the operator was given. Private key content must be refused before anything is sent. Key options such as `command=` and `restrict` are passed through on purpose.
  3. Values a calling script takes from somewhere else, such as a host name read from an inventory, a `-t` target path or a key path. A host name starting with `-` must reach `ssh` as a host name, never as an option. A target path with quotes, `!`, a carriage return or a leading `-` must stay data for the remote login shell, csh, tcsh and fish included.
  4. The existing contents of the remote authorized-keys file, which the script appends to and must not damage.
- The operator's own command line, environment, `ssh` configuration and `~/.ssh` are trusted: whoever controls them already runs commands as the operator. Links in a target path are followed, as in the upstream script.

## Components that matter most / least
- Most: `src/remote_script.rs` (the Unix script text), `src/windows_script.rs` (the Windows script and its handling of the key file's access rights), `src/result_line.rs` (the parser of the destination's output), `src/installed_check.rs` (classifies the `ssh` log and messages), `src/key_input.rs` (input checks), `src/cli_args.rs`, `src/app.rs` and `src/app/` (how `ssh` command lines are built and in what order), `src/trace.rs` (quoting of `-x` output).
- Less: `src/platform.rs`, `src/ssh_process.rs`, `src/shell_family.rs`, `src/default_key.rs`.
- Out of scope: `tests/` and everything under it, including the pinned copy of the upstream script in `tests/upstream/` and the disposable fixtures in `tests/environments/`, which hold accounts that are weak on purpose; `scripts/`, `hooks/`, `docs/`; OpenSSH itself (report to OpenSSH).
- This image is Linux. The Windows-only code in `src/windows_script.rs` and `src/platform.rs` can be read and reasoned about but not run here; a report on it should say how it was reached.

## How to exercise it
- The binary is `/src/target/debug/ssh-copy-id`. The tests that need a Docker host are marked `#[ignore]` and do not run here. Run the others as the ordinary user the image has, because root ignores file modes and `s10_unwritable_file_is_left_unchanged_and_reported`, `s12_unreadable_nonempty_file_is_not_written` and `s45_unwritable_parent_is_reported_and_left_unchanged` fail as root:

```sh
runuser -u builder -- env CARGO_HOME=/home/builder/.cargo cargo test --locked --no-fail-fast
```

- To run the command against a real server, start the sshd in the image on loopback and install a key for `keyuser` with a key the server already accepts:

```sh
install -d -m 700 ~/.ssh
ssh-keygen -q -t ed25519 -N '' -f /tmp/control
ssh-keygen -q -t ed25519 -N '' -f ~/.ssh/id_ed25519
install -d -m 700 -o keyuser -g keyuser /home/keyuser/.ssh
install -m 600 -o keyuser -g keyuser /tmp/control.pub /home/keyuser/.ssh/authorized_keys
/usr/sbin/sshd -p 2222 -o ListenAddress=127.0.0.1 -o PasswordAuthentication=no
/src/target/debug/ssh-copy-id -i ~/.ssh/id_ed25519 -p 2222 -o IdentityFile=/tmp/control \
  -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no keyuser@127.0.0.1
cat /home/keyuser/.ssh/authorized_keys
```

- The command warns that the key could not be checked, because the key the server already accepts is a second identity, and that the installed key could not be verified for the same reason. Both are expected here and are not findings.
- To play a hostile destination, replace `ssh` with a script earlier in `PATH` that prints what a server could, or run a modified sshd; the command trusts neither.

## How you rate severity
- Critical: a private key, or anything of the operator's other than the public key, is sent to the destination; or what the destination sends makes the command run something or write a file locally.
- High: a key the operator did not select is installed; a key is written to a file other than the one reported; existing content of the authorized-keys file is changed or lost beyond the bytes the command itself added; a value that should be data reaches a shell as syntax on the destination.
- Medium: a false report, that is, a key reported written, installed or verified that is not, or the reverse; the installed-key check classing an identity wrongly so that a key is skipped or duplicated; a crash or a hang caused by the destination's output or by a key file that leaves a write unreported.
- Low: a crash or a hang that the operator ends with an interrupt and that leaves nothing written; a wrong message with the right outcome.
- Not a vulnerability: anything that needs control of the operator's own command line, environment, `ssh` configuration or `~/.ssh`; a hostile destination that only refuses to answer; `command=` and other options kept in a key line.

## Anything to leave alone
- The differences from upstream recorded in `docs/compatibility.md` and `docs/definitions.md` are decisions. Behaviour that differs from the upstream script is a finding only if it also fits one of the reasons given there.
- The `-s` option is not available in this release.
- Host key checking is `ssh`'s and the operator's `ssh` configuration's; the command does not add its own.
- Two installations at the same time append to the same file with no lock, as the upstream script does.
