# User Actions and Expected Outcomes

English | no Japanese counterpart yet

[Design](design.md) | [Differences from upstream](compatibility.md) | [Validation plan](validation.md)

This table lists what a user of `ssh-copy-id` can do and what they expect to
happen, one row per action in a state that changes the outcome. Each row reads
as Given / When / Then from the user's side. The *Pinned by* column names the
tests that fail when the row stops holding; a row with `none` is not pinned.
The *Differs* column says whether the behavior seen today differs from Then:
`no` means a pinning test asserts exactly the Then; `no (read)` means the code
was read and run once but no test keeps it; `not run` means nobody has run it.

Test names are those in `src/` and `tests/`; the prefix before the first
underscore is enough to find one.

## Arguments

| ID | Given | When | Then | Pinned by | Differs |
| --- | --- | --- | --- | --- | --- |
| A-01 | No arguments | `ssh-copy-id` is run | Only the usage is printed, exit 1 | m06, p07 | no |
| A-02 | Any state | `-h` is given | Only the usage is printed | m07, p10 | no |
| A-03 | Any state | An unknown option letter or long option is given | It is named as bash `getopts` names it, with the usage | m05, m08, m11, p12, p22 | no |
| A-04 | Any state | An option that needs a value is last | The missing value is reported as `getopts` reports it | m09, p09, p33, p42 | no |
| A-05 | Any state | `-i` is given twice | An error, framed by blank lines as upstream | m10, p18 | no |
| A-06 | Any state | Two destinations are given | An error naming the extra arguments | p08 | no |
| A-07 | Any state | The destination names a key file | A missing-hostname error suggesting `--` | m12, p23, p24 | no |
| A-08 | Any state | `-p`, `-o`, `-F`, `-i`, `-t` take their value attached or separate | Both forms mean the same | p03-p06, p32, p38 | no |
| A-09 | Any state | `-o`/`-F` are repeated | They keep their order | p05 | no |
| A-10 | Any state | `-s` is given | The unsupported-option message of this release | p11, m11 | no |
| A-11 | Any state | `--target-os` is anything but `unix` or `windows` | The accepted values are named | p41, m17 | no |
| A-12 | Any state | `-f`, `-n`, `-x` stand alone or grouped | Each takes effect; the rest is unchanged | p26-p30, p35-p36 | no |
| A-13 | Any state | The destination starts with a dash | It reaches `ssh` after `--` | a72, s47 | no |

## Key selection

| ID | Given | When | Then | Pinned by | Differs |
| --- | --- | --- | --- | --- | --- |
| K-01 | A readable `.pub` and its private key | `-i file` | That key is installed | a02, i1 | no |
| K-02 | `-i` without a `.pub` suffix | The run starts | The suffix is added | p01 | no |
| K-03 | No `-i`, no agent keys | The run starts | The newest `id_*.pub` with a private key is installed | b01, i20 | no |
| K-04 | No `-i`, an agent that holds keys | The run starts | The agent's keys are installed together, each checked alone | c01, c02, i22 | no |
| K-05 | No `-i`, no agent keys, no default file | The run starts | `No identities found`, exit 1, nothing installed | b05 | no |
| K-06 | `-i` names a file that does not exist | The run starts | The file is named, exit 1, no connection | a13, a54 | no |
| K-07 | The private key of the selected key is missing | Without `-f` | Stops before any connection, names the private key | a14, a26, a52, a53 | no |
| K-08 | The key file holds two keys | The run starts | Stops before any connection, says it holds 2 keys | a12, d05 | no |
| K-09 | The key file holds only a comment or is empty | `-i file` | `No identities found in '<file>'`, no connection | g01, key_input a21, a22 | no |
| K-10 | The key file holds a private key | Also with `-f` | Rejected before any connection | a08, d04 | no |
| K-11 | The key file has a NUL, a stray CR, a bad line or a BOM mid-file | The run starts | Rejected with the line number before any connection | a74, key_input a05, a14, a15, a17 | no |
| K-12 | The key file starts with a BOM or has CRLF lines | The run starts | The BOM is removed; CRLF lines are sent as given | key_input a04, a02, i35, o6 | no |
| K-13 | The key is a certificate | The run starts | It is installed without a check | a49, d08 | no |
| K-14 | `-i` with `~` or `\` in the path | The run starts | `~` is expanded with the home directory | a20, a76 | no |

## Installing

| ID | Given | When | Then | Pinned by | Differs |
| --- | --- | --- | --- | --- | --- |
| I-01 | The key is not installed, `authorized_keys` is missing | The run starts | The directory and file are created private, the key is added and verified | a02, s02, s09, i1 | no |
| I-02 | The key is already installed | The run is repeated | Nothing is written, "skipped" is reported | a01, i2 | no |
| I-03 | Another key logs in, the selected one is not installed | The run starts | The check is inconclusive; installs with a warning | a03, i3 | no |
| I-04 | The file lacks a final newline or is empty | The key is added | A newline is added first only if the file has content | s04, s03, i4, i9 | no |
| I-05 | `-f` | The run starts | The key is installed without any check or verification | d01, i23, i24 | no |
| I-06 | `-n` | The run starts | The check runs, the missing keys are listed, nothing is written | f01, i25, i26 | no |
| I-07 | `-n -f` | The run starts | No connection is made, the key is listed | f03, i28 | no |
| I-08 | The key file has comments and blank lines | The run starts | They are written too, only keys are numbered | a25, s17, i15 | no |
| I-09 | `-t path` | The run starts | The key goes to that file, parents created private, an existing parent keeps its mode | i29, i30, s43, s44 | no |
| I-10 | `-t` path holds quotes, spaces, `!`, `$` | The run starts | It is data, never code | i31, s07, s38, s39 | no |
| I-11 | `-t` path holds a line feed | The run starts | Stops before anything runs | t01, s42 | no |
| I-12 | `-x` | The run starts | Each client command is printed before it runs | x01, i34 | no |
| I-13 | Several agent keys, one rejected on verification | The run finishes | The warning names the key | c12, c15 | no |
| I-14 | The destination OS is not known | Without `--target-os` | The shell family is detected once more before writing | a63, a66, a64 | no |
| I-15 | The written key is not accepted on verification | The run finishes | A warning, exit 0, the reason is named | a07, t09, t10 | no |

## Destination states that change the outcome

| ID | Given | When | Then | Pinned by | Differs |
| --- | --- | --- | --- | --- | --- |
| D-01 | `authorized_keys` cannot be read or written | The run starts | Nothing is written, the key is reported failed | s10, s12, i5, i10, v04 | no |
| D-02 | The target is a FIFO or a directory | The run starts | Not written, no hang | s16, i16, w11 | no |
| D-03 | `~/.ssh` is a regular file | The run starts | Nothing is written, the key is reported failed, the file is untouched | g02 | no (read) |
| D-04 | The home directory cannot be entered | The run starts | Nothing is written | s35 | no |
| D-05 | The disk fills during the write | The run is under way | The partial line is removed; the report says what stayed | s19, i17, a05, a29 | no |
| D-06 | Another writer appends during the run | The run is under way | Their line is kept, the outcome is `uncertain` when the rollback cannot be confirmed | s28, s32, o5, w22 | no |
| D-07 | The target is a symlink to a regular file | The run starts | The key is appended to the file the link points to; the link stays | g03 | not run (script read: `[ -f ]` and `>>` follow the link) |
| D-08 | A Windows default shell (`cmd`, Windows PowerShell, `pwsh`) | The run starts | The key is installed and logs in | v01, w06 | no |
| D-09 | An administrator on Windows | The run starts | The shared administrators file is used, its ACL kept | v07, v08, w10, w26 | no |
| D-10 | OpenWrt as `root` | The run starts | The Dropbear file is used | o1, s14 | no |
| D-11 | A Windows path the key cannot be written to | The run starts | Nothing is written | w39, w45, w47, w13 | no |

## Connection and authentication

| ID | Given | When | Then | Pinned by | Differs |
| --- | --- | --- | --- | --- | --- |
| C-01 | The host key changed | The run starts | Stops before writing | a04, i7, v06 | no |
| C-02 | The password is wrong | The run starts | Nothing is written | i11, v06 | no |
| C-03 | No network, or `ssh` exits 255 before any report | The run starts | Says nothing was written if authentication failed | a21, a65 | no |
| C-04 | `ssh` cannot be started | The run starts | The failure is named, the scratch directory is removed | a42 | no |
| C-05 | No console and no askpass | The run starts | `ssh` runs in batch mode | a09, w01, w02, d11 | no |
| C-06 | A banner forges an authentication line | The check runs | It is not taken as installed | a31, i14 | no |
| C-07 | A user configuration forces a terminal | The run starts | The installation does not hang | a16, i13 | no |
| C-08 | An untested `ssh` version | The run starts | A warning, the run goes on | a10 | no |

## Interruptions

| ID | Given | When | Then | Pinned by | Differs |
| --- | --- | --- | --- | --- | --- |
| X-01 | Ctrl-C during the check | The run is under way | Exit 1, nothing written, the scratch directory removed | a45, a46, a75, i01 | no |
| X-02 | Ctrl-C during the installation | The run is under way | The added keys are reported, verification is skipped | a47, d10 | no |
| X-03 | Ctrl-C during verification | The run is under way | Exit 1 | a48 | no |
| X-04 | The process is killed | The run is under way | The scratch directory of that run stays | i02 | no |

## Not covered

Two devices running the same install at the same time on one destination:
only the appended lines are pinned (D-06, `w32`); that both runs may add the
same key is accepted by D-01 in the compatibility table. A destination that
needs a password per connection asks again for the shell-family detection (I-14);
no test reads the prompt itself, because it comes from `ssh`.
