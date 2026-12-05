# Validation Plan

This document tracks experiments against the accepted [design](design.md):
the matrix states the current status of each scenario, and the dated runs
behind it are in the [validation results](records/validation-results.md).
Passing a fixture test demonstrates the tested OpenSSH behavior; it does not
demonstrate that the Rust product implements it; product behavior is covered by
the U rows. Behavioral differences remain indexed in [compatibility](compatibility.md).

## Recording Policy

- Record the date, OS/build, client/server versions, command, and assertions.
- Use `passed`, `failed`, or `pending`; never count an unrun scenario as passed.
- Keep reproducible scripts beside their fixtures. Keep generated private keys,
  raw logs, and transient results under ignored `work/`, outside documentation.
- Add each run as a dated section of the
  [validation results](records/validation-results.md), in date order.
- Describe setup failures separately from product differences. Link accepted
  decisions to the design at the commit the record is written against, rather
  than duplicating their rationale here.
- Use isolated fixtures for default-shell, server-configuration, and destructive
  permission scenarios. Preserve failed-run evidence and report cleanup failures.

## Matrix

| ID | Scenario | Status | Evidence / next action |
| --- | --- | --- | --- |
| L01 | Selected B versus authorized A, direct and one jump | Passed | [Linux prototype](../tests/prototypes/identity-isolation/README.md): 14 checks; fixed configuration only. |
| L02 | Linux sshd fixture for Rust CLI integration tests | Passed | [smoke.sh](../tests/environments/linux/smoke.sh): key-only and password accounts, run by the CI `linux-fixture` job. |
| L03 | OpenWrt destination fixture: BusyBox ash and Dropbear | Passed | [smoke.sh](../tests/environments/openwrt/smoke.sh): root with a per-run password and a control key on stock OpenWrt 24.10.8, whose BusyBox has no `od`. [OpenWrt run](records/validation-results.md#openwrt-destination-and-key-line-endings-2026-10-09): the script then needed `od`. With `hexdump` in its place, the 6 tests of [openwrt_destination.rs](../tests/openwrt_destination.rs) pass, a CRLF key file included; run in the CI `linux-fixture` job. |
| W01 | Administrator login, remote execution, stdin, guest metadata | Passed | [Test-Smoke.ps1](../tests/environments/windows/Test-Smoke.ps1). |
| W02 | Standard-user key absent / installed / removed | Passed | [Test-StandardUser.ps1](../tests/environments/windows/Test-StandardUser.ps1), initialized profile. |
| W03 | Standard-user CRLF/LF stdin and explicit cmd exit 37 | Passed | Same script; default shell remains cmd. |
| W04 | Standard-user SFTP binary upload, download, byte comparison, deletion | Passed | Same script; not an append or atomic-replacement test. |
| W05 | Windows PowerShell as the sshd default shell | Passed | [Cloned fixture](records/validation-results.md#windows-powershell-default-shell-2026-09-23), both account tests; a native child command's nonzero exit code reaches the client as 1. |
| W06 | pwsh as the sshd default shell | Passed | [Cloned fixture with PowerShell 7.6.7](records/validation-results.md#pwsh-default-shell-w06-2026-10-14), both account tests; exit statuses as under Windows PowerShell (W05). [The shared file and `-t`](records/validation-results.md#pwsh-default-shell-on-the-shared-file-guest-2026-10-24) pass under it too. |
| W07 | Default administrator shared key-file scope and invalid ACL rejection | Passed | [An inherited profile ACL alone passes sshd's check](records/validation-results.md#inherited-profile-acl-w07-first-check-2026-10-13), and an extra writable entry for `BUILTIN\Users` fails it. [The shared file](records/validation-results.md#shared-administrator-file-w07-2026-10-22) is appended to with its ACL kept, or created with Administrators and SYSTEM only, and the keys log in. [A second administrator](records/validation-results.md#release-review-for-011-w07-w11-2026-10-22) appends to a file the first one created, and both keys log in. [An existing shared file](records/validation-results.md#extra-entries-on-the-shared-file-w07-2026-10-24) keeps an extra entry for Users: with write access sshd refuses it, with read access only it accepts it. |
| W08 | Custom authorized-key paths and existing parent ACL preservation | Passed | [With sshd reading a file outside the profile](records/validation-results.md#custom-target-on-a-windows-destination-w08-2026-10-24), a key file `-t` creates there gets three entries and logs in while its directory lets Authenticated Users modify it; an existing file inheriting that entry keeps its ACL and sshd refuses it for that entry. An administrator's `-t .ssh\authorized_keys` appends to the profile file and leaves the shared file alone. [An administrator's created file for another account](records/validation-results.md#release-review-for-012-w08-2026-10-25) lets that account log in. |
| W09 | Destination shell-family probe outputs under `cmd.exe`, Windows PowerShell, `pwsh`, `sh`, `bash`, and `dash` | Passed | [Probe outputs](records/validation-results.md#shell-family-probe-w09-2026-10-14) under each, also `tcsh`, `pwsh` as a Linux login shell, and startup steps that print a line. |
| W10 | A Windows sshd whose default shell starts WSL, and an sshd inside WSL | Passed | [Probe outputs and key files](records/validation-results.md#wsl-default-shell-and-sshd-inside-wsl-w10-2026-10-15): with `wsl.exe` or `bash.exe` as the default shell the probe stops the run, and a key in the WSL home does not authenticate; an sshd inside WSL answers as a Unix-like shell and reads the WSL home. |
| W11 | Windows key input past about 4 KB on stdin | Passed | [The end of input does not arrive; the loader stops at its terminator](records/validation-results.md#release-review-for-011-w07-w11-2026-10-22). |
| U01 | Stage 1: CLI installs one key on a Unix-like destination; requirements 1, 2, 3, 7, and 8 | Passed | [Stage 1 run](records/validation-results.md#stage-1-on-a-unix-like-destination-2026-10-01): 19 tests of [unix_destination.rs](../tests/unix_destination.rs) against L02 with both tested Windows clients, also run in CI. |
| U02 | Stage 1.5: `-n`, `-f`, `-t`, `-i` without a file, default key selection, agent keys, and `-x` on a Unix-like destination; requirements 4 and 5 | Passed | [Stage 1.5 run](records/validation-results.md#fixture-tests-u02): 35 tests of [unix_destination.rs](../tests/unix_destination.rs) against L02 with both tested Windows clients, except i22 with Windows OpenSSH, whose agent A02 covers; also run in CI. |
| U03 | Stage 2: CLI installs one key for a standard Windows user; requirements 1, 2, 3, 7, and 8 under `cmd.exe`, Windows PowerShell, and `pwsh` default shells | Passed | [Stage 2 run](records/validation-results.md#stage-2-on-a-windows-destination-2026-10-21): 7 tests of [windows_destination.rs](../tests/windows_destination.rs) under each default shell, also the administrator stop; [rechecked](records/validation-results.md#recheck-after-the-release-review-2026-10-22) under `cmd.exe` and Windows PowerShell after the release review. |
| K01 | Line endings and encoding sshd accepts in authorized_keys (line endings, D-07) | Passed | 2026-10-09, checked by logging in with the key: a key line ending in CR authenticates, with or without a comment, on OpenSSH 9.6p1 (L02 image), [OpenSSH 7.6p1, Dropbear 2022.82, 2024.86 and 2025.89, and Windows OpenSSH 9.5p2](records/validation-results.md#key-line-endings-k01). A line starting with a UTF-8 BOM is rejected on all of them, except that Windows OpenSSH accepts one at the start of the file. |
| A01 | Password and passphrase prompts with public keys on stdin, cancellation, no terminal, agent confirmation | Passed | [Prompt experiment](../tests/prototypes/ssh-prompt/README.md): prompts and cancellation pass with both tested Windows clients; no-terminal behavior differs by client; the Windows agent refuses keys with confirmation. [Through the CLI](records/validation-results.md#authentication-prompts-through-the-cli-a01), with `ssh`'s streams on files, prompts and Ctrl-C pass with both clients and a run without a console fails at once. |
| C01 | Windows client run without a console, from an sshd session | Passed | In the dockur Windows 11 guest's sshd session, Windows OpenSSH 9.5p2 hung on `ssh -G` with stderr on a pipe and on the installation with stdin and stdout on pipes; with every stream on a file, the run appends and verifies the key, and a second run skips it. The same run passes in the desktop session (A02). |
| C02 | A destination starting with `-` after `--` (D-25) | Passed | 2026-11-21, `ssh -G -a -x -- -oProxyCommand=echo_marker exit` on Windows 11 with `OpenSSH_for_Windows_9.5p2` and Git for Windows `OpenSSH_10.0p2`, and on Ubuntu 24.04.4 in WSL with `OpenSSH_9.6p1 Ubuntu-3ubuntu13.14`: each refuses it with "hostname contains invalid characters"; without `--`, 10.0p2 and 9.6p1 report `proxycommand echo_marker` and `hostname exit`. A client without that check is not tested. |
| A02 | Agent-selected identities | Passed | Linux: a private `ssh-agent` with two keys, one installed, appends only the other (`unix_destination` i22 and golden scenario 16). Windows: in a dockur Windows 11 guest's desktop session, with `SSH_AUTH_SOCK` unset and two keys in the guest's own OpenSSH 9.5p2 agent, one installed on L02, the run appends and verifies only the other, and a second run skips both (D-20). |
| F01 | Interrupted writes and uncertain remote state | Pending | Inject disconnects and record actual file state and exit status. |
| P01 | Rust CLI behavior versus pinned upstream | Passed for the covered scenarios | [p01_golden.rs](../tests/p01_golden.rs) runs 29 scenarios with both tools against L02 in the CI `linux-fixture` job; every difference left is tagged with its D-xx, STAGE-1.5 (the usage while `-s` is missing), or SHELL reason. |
| P02 | Option order, `--`, and repeated options compared with the pinned upstream script | Pending | The parser follows upstream's `getopts` loop as read from the script, in the unit tests of [cli_args.rs](../src/cli_args.rs); no golden scenario runs the pinned script with them. |
| P03 | A destination given as an IPv6 address | Pending | No test runs one. |
| P04 | A key file path that is not UTF-8, on a Unix-like client | Pending | No test runs one. Drive-letter paths on Windows clients are exercised by U01, U02 and `windows_identity_path`. |
