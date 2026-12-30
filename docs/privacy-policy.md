# Privacy Policy

Effective 2026-12-19. Last updated 2026-12-30.

The author of ssh-copy-id receives no information about you. This policy states what the tool stores on your PC and where it sends it.

ssh-copy-id has no server, no account, no telemetry and no update check. It runs on your machine and reaches a remote account only through the OpenSSH client, `ssh`, that you already have. It has no dependencies and no network code of its own; the only programs it starts are `ssh` and `ssh-add`.

## Which versions this covers

Version 0.1.3 and every later version.

## What it stores on your machine

For each run it creates two kinds of directory inside `.ssh` in your home directory (`%USERPROFILE%` on Windows). Both kinds are named `ssh-copy-id.` followed by ten hexadecimal digits:

| Directory | Holds |
| --- | --- |
| Run directory (one per run) | `ssh`'s verbose log of each login test (`check-N.log`, `verify-N.log`). A log can name the account, the host and the fingerprints of the keys offered. When the keys come from the agent, it also holds one `agent-key-N.pub` per public key line. |
| Command directory (one per `ssh` or `ssh-add` command) | The command's standard input (the public key lines and the `-t` path sent), its standard output and its standard error. |

On Unix-like systems, only your user account can enter these directories. On Windows they inherit the access list of `.ssh`. Nothing else is written locally: no settings, cache, history or log file. Your key files are only read. `ssh` itself may update `known_hosts` and other files as your `ssh` configuration says.

Your private key is used only by `ssh`, to prove the login is yours. A key file that holds private key material is refused before anything is sent. This also applies when `-f` is given.

## What it shows

It prints the outcome of each key and a suggested login command. `-n` prints the public key lines it would install. `-x` prints each `ssh` command line, with the destination, the options and the local paths, but not the data sent on its input.

## What it sends

Only through `ssh`, only to the destination you name:

- the public key lines, each including its comment (often `user@host`), and the `-t` path if you give one;
- the commands that test whether a key is already installed, determine whether the destination is Windows, and append the keys to the remote key file.

The one remote file it writes is the file `-t` names, for every account. Without `-t` it is `.ssh/authorized_keys` in the account's home directory (on a Windows destination, in the account's profile), except that an administrator account on a Windows destination uses `administrators_authorized_keys` under `%ProgramData%\ssh`, and an account with user id 0 on OpenWrt uses `/etc/dropbear/authorized_keys`. Missing parent directories of the file are created, on a Unix-like destination and on a Windows one. The shared administrator file is used only without `-t`: when its directory `%ProgramData%\ssh` is missing, it is not created and nothing is written. `ssh` asks for passwords and passphrases on your terminal, or the program named by `SSH_ASKPASS` asks for them; ssh-copy-id never reads them.

## Retention and deletion

When a run ends in success or in error, it removes its directories. On a Unix-like system it also removes them on Ctrl-C. If the process is killed, for example by `kill -9` or a power loss, the directories stay, with the public keys and logs inside. A directory it could not remove stays too. Delete the `ssh-copy-id.*` directories in `.ssh` to remove them.

A key it installs stays in the remote key file until you delete its line; ssh-copy-id does not remove keys.

## Your responsibility

- Name a destination you trust, and install only keys you mean to give that account, comment included.
- Keep the output of `-n` and `-x`, and any file you redirect it to, as private as the host names and paths in it need.
- The `ssh` options you pass with `-o` and `-F` decide how the connection behaves, including proxies, `known_hosts` and logging; those are `ssh`'s, not ssh-copy-id's.

## Where you get it

The terms of crates.io, GitHub (for the releases) and winget may let them record that you downloaded ssh-copy-id; none of that reaches its author.

## Reporting a problem

Report an error in this page, or a case where data goes elsewhere than it says, as described in [SECURITY.md](../.github/SECURITY.md).
