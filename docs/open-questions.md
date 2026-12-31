# Open Questions

What is not decided yet. When an item is decided, it is removed here and the
result is stated in the [design](design.md).

| Question | Related to |
| --- | --- |
| `cargo install` on Linux installs a binary named `ssh-copy-id`, which can shadow OpenSSH's command in `PATH`, while Linux packages use `ssh-copy-id-rs`. Which name should the crate's binary use on Linux? | Crate publishing and Linux distribution |
| When to ship an `aarch64-pc-windows-msvc` build; no fixture runs on Arm | Release targets |
| Package names for APT, pacman, and similar systems | Linux packages (stage 3) |
| Install channels beyond crates.io, GitHub releases, and winget | Releases after v0.0.1 |
| How `-s` tells authentication rejection apart from other failures when the SFTP session cannot be established (D-02) | `-s` (stage 3) |
| How much concurrency `-s` supports beyond the change check before upload (D-08) | `-s` (stage 3) |
| How `-s` finds `sftp`, and whether it must come from the same OpenSSH installation as `ssh` | `-s` (stage 3) |
| Whether upstream treats a remote startup file that reads stdin, and so truncates the keys, as a bug or as an accepted limit; upstream's repository, Debian and Red Hat trackers, and the OpenSSH manuals have no record, while mindrot Bugzilla (behind a login) and the openssh-unix-dev archive were not searched | Key transport on stdin; this tool behaves as upstream until settled |
| When to add the planned optimization that isolates the selected key, turning Inconclusive checks into conclusive ones | Selected-identity check (D-01) |
| Which of a separate private repository or a runner created per dispatched run hosts the Windows fixture in CI, and whether a prepared guest disk may be distributed to hosted runners | Windows fixture in CI; the evaluation image's redistribution terms |
| How the post-installation verification should report a selected key whose private key needs a passphrase and no agent holds: it now says the server still rejects the key and points at the file permissions | Post-installation verification (D-06) |
| Whether a Windows account that has never signed in, and so has no profile, is a supported destination: sshd rejected a key written to the profile path before the profile was created, and accepted it after | Windows destinations |
| Whether a lone surrogate in a Windows argument reaches `ssh.exe` unchanged; a documented check and a test in CI on Windows once arguments are carried through will decide it | Non-Unicode arguments |
