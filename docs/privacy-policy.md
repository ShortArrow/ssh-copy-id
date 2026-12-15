# Privacy Policy

Effective 2026-12-15. Last updated 2026-12-15.

The author of ssh-copy-id receives no information about you. This policy states what the tool stores on your PC and where it sends it.

ssh-copy-id has no server, no account, no telemetry and no update check. It runs on your machine and reaches a remote account only through the OpenSSH client, `ssh`, that you already have. It has no dependencies and no network code of its own; the only programs it starts are `ssh` and `ssh-add`.

## Which versions this covers

Version 0.1.3 and every later version.

## What it stores on your machine

For each run it creates two kinds of directory inside `.ssh` in your home directory (`%USERPROFILE%` on Windows), each named `ssh-copy-id.` followed by ten hexadecimal digits:

| Directory | Holds |
| --- | --- |
| One for the run | `ssh`'s verbose log of each login test (`check-N.log`, `verify-N.log`), which can name the account, the host and the fingerprints of the keys offered, and, when the keys come from the agent, one `agent-key-N.pub` per public key line |
| One for each `ssh` or `ssh-add` command | Its standard input (the public key lines and the `-t` path sent), its standard output and its standard error |

On Unix-like systems only you can enter them. On Windows they inherit the access list of `.ssh`. Nothing else is written locally: no settings, cache, history or log file, and your key files are only read. `ssh` itself may update `known_hosts` and other files as your `ssh` configuration says.

Your private key is used only by `ssh`, to prove the login is yours. A key file that holds private key material is refused before anything is sent, with `-f` too.

## What it shows

It prints the outcome of each key and a suggested login command. `-n` prints the public key lines it would install. `-x` prints each `ssh` command line, with the destination, the options and the local paths, but not the data sent on its input.

## What it sends

Only through `ssh`, only to the destination you name:

- the public key lines, each with its comment, which is often `user@host`, and the `-t` path if you give one;
- the commands that test whether a key is already installed, tell a Windows destination from another, and append the keys to `authorized_keys`.

The one remote file it writes is that account's `authorized_keys`; on a Windows administrator account it is `administrators_authorized_keys`. On a Unix-like destination, missing parent directories of a `-t` path are created. Passwords and passphrases are asked by `ssh` on your terminal, or by the program `SSH_ASKPASS` names; ssh-copy-id never reads them.

## Retention and deletion

When a run ends, by success or error, or on a Unix-like system by Ctrl-C, it removes its directories. If the process is killed, as by `kill -9` or a power loss, they stay, with the public keys and logs inside; so can a directory it could not remove. Delete the `ssh-copy-id.*` directories in `.ssh` to remove them.

A key it installs stays in the remote `authorized_keys` until you delete its line; ssh-copy-id does not remove keys.

## Your responsibility

- Name a destination you trust, and install only keys you mean to give that account, comment included.
- Keep what `-n` and `-x` print, and what you redirect it to, as private as the host names and paths in it need.
- The `ssh` options you pass with `-o` and `-F` decide how the connection behaves, including proxies, `known_hosts` and logging; those are `ssh`'s, not ssh-copy-id's.

## Where you get it

The terms of crates.io, GitHub (for the releases) and winget may let them record that you downloaded ssh-copy-id; none of that reaches its author.

## Reporting a problem

A way this page is wrong, or a case where data goes elsewhere than it says, is reported as described in [SECURITY.md](../.github/SECURITY.md).
