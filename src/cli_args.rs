//! Command-line parsing for the stage 1.5 subset of the upstream options.

use crate::os_bytes;
use crate::shell_family::ShellFamily;
use std::ffi::{OsStr, OsString};
use std::path::PathBuf;

/// An option passed through to `ssh`, in the order the user gave it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum SshOption {
    /// `-o option`
    Option(OsString),
    /// `-F config`
    Config(OsString),
}

/// Which keys the arguments select.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum KeySelection {
    /// `-i file`.
    File {
        /// The `-i` argument, with `.pub` added when absent.
        public_key: PathBuf,
        /// The public key file without `.pub`.
        private_key: PathBuf,
    },
    /// `-i` without a file: the default key file, as upstream's
    /// `use_id_file "${OPTARG:-$DEFAULT_PUB_ID_FILE}"`.
    DefaultFile,
    /// No `-i`: the agent's keys, otherwise the default key file.
    Unspecified,
}

/// A parsed invocation: one destination and the selected keys.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Invocation {
    /// `[user@]host`, passed to `ssh` unchanged.
    pub destination: OsString,
    /// The keys `-i` selects, or `Unspecified` without `-i`.
    pub key: KeySelection,
    /// `-p port`, passed to `ssh` unchanged.
    pub port: Option<OsString>,
    /// `-o` and `-F` options in their original order.
    pub ssh_options: Vec<SshOption>,
    /// `-f` and where it stands relative to `-i`.
    pub force: Force,
    /// `-n`: the keys that would be installed are listed instead of installed.
    pub dry_run: bool,
    /// `-t target_path`, as given; the last one counts, as in upstream.
    pub target: Option<String>,
    /// `-x`: each client command is printed before it runs, and the
    /// installation script traces itself with `set -x`.
    pub trace: bool,
    /// `--target-os`: the shell family that replaces detection; the last one counts.
    pub target_os: Option<ShellFamily>,
}

/// Whether `-f` was given and whether it preceded the key selection. Upstream
/// selects the key file of `-i` when `getopts` reaches `-i`, requiring its
/// private key unless `-f` has been seen; without `-i` it selects after all
/// options. Either way, `-f` skips the installed-key check and the verification.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Force {
    /// No `-f`.
    Off,
    /// `-f` before `-i`, or without `-i`: the private key file is not required,
    /// and the login hint names `-i` without it, as upstream's unset `PRIV_ID_FILE`.
    BeforeKeySelection,
    /// `-f` only after `-i`: the private key file is required and the login
    /// hint names it, as without `-f`.
    AfterIdentity,
}

impl Force {
    /// Whether `-f` was given.
    pub fn is_on(self) -> bool {
        self != Force::Off
    }
}

/// Why the arguments do not form an invocation. Every variant exits 1, as upstream's usage does.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ArgsError {
    /// `-h` or `-?`.
    Help,
    /// No destination was given.
    NoDestination,
    /// Arguments remain after the destination.
    TooManyArguments(Vec<OsString>),
    /// An option that takes a value was last.
    MissingValue(char),
    /// `-i` was followed only by the last argument, and that argument names a
    /// key file, so upstream takes it for a forgotten destination. Holds the argument.
    MissingHostname(OsString),
    /// `-i` was given more than once.
    RepeatedIdentity,
    /// An upstream option that this release does not implement yet.
    Unsupported(char),
    /// An option letter upstream's `getopts` does not accept.
    IllegalOption(char),
    /// A long option, which upstream does not have.
    Unknown(OsString),
    /// `--target-os` with a value other than `unix` or `windows`, or with none.
    InvalidTargetOs(Option<OsString>),
    /// An argument that must be text, or be cut into parts, is not valid
    /// Unicode. Holds the whole argument.
    NotUnicode(OsString),
}

/// Parses the arguments after the program name.
///
/// Options follow upstream's `getopts` rules: they end at `--` or at the first
/// argument that does not start with `-`, flags may be grouped, and `-o`, `-F`,
/// `-p` and `-t` take their value attached or as the next argument. `-i` takes the
/// next argument as its file unless it looks like an option, as upstream does; when
/// that argument is the last one, it is the destination and `-i` has no file,
/// unless `names_a_key_file` holds for it, which is upstream's missing hostname.
///
/// The destination, the `-i` file and the values of `-p`, `-o` and `-F` are kept
/// as the operating system gave them. The values of `-t` and `--target-os` are
/// text, so one that is not valid Unicode is `ArgsError::NotUnicode`.
pub fn parse(
    args: &[OsString],
    names_a_key_file: &dyn Fn(&OsStr) -> bool,
) -> Result<Invocation, ArgsError> {
    let mut key = None;
    let mut port = None;
    let mut ssh_options = Vec::new();
    let mut force = Force::Off;
    let mut dry_run = false;
    let mut target = None;
    let mut trace = false;
    let mut target_os = None;
    let mut index = 0;
    while let Some(arg) = args.get(index) {
        index += 1;
        let bytes = bytes_of(arg)?;
        if bytes == b"--" {
            break;
        }
        if let Some(attached) = long_value(bytes, b"--target-os") {
            let value = match attached {
                Some(value) => Some(text(part_of(arg, value)?, arg)?),
                None => {
                    index += 1;
                    args.get(index - 1)
                        .map(|next| text(next.clone(), next))
                        .transpose()?
                }
            };
            target_os = Some(shell_family(value)?);
            continue;
        }
        if bytes.starts_with(b"--") {
            return Err(ArgsError::Unknown(arg.clone()));
        }
        let Some(flags) = bytes.strip_prefix(b"-").filter(|rest| !rest.is_empty()) else {
            index -= 1;
            break;
        };
        for (at, flag) in flags.iter().copied().map(char::from).enumerate() {
            match flag {
                'o' | 'F' | 'p' | 't' => {
                    let attached = &flags[at + 1..];
                    let (value, holder) = if attached.is_empty() {
                        index += 1;
                        let next = args.get(index - 1).ok_or(ArgsError::MissingValue(flag))?;
                        (next.clone(), next)
                    } else {
                        (part_of(arg, attached)?, arg)
                    };
                    match flag {
                        'o' => ssh_options.push(SshOption::Option(value)),
                        'F' => ssh_options.push(SshOption::Config(value)),
                        't' => target = Some(text(value, holder)?),
                        _ => port = Some(value),
                    }
                    break;
                }
                'i' if key.is_some() => return Err(ArgsError::RepeatedIdentity),
                'i' => {
                    key = Some(match &args[index..] {
                        [last] if names_a_key_file(last) => {
                            return Err(ArgsError::MissingHostname(last.clone()));
                        }
                        [file, _, ..] if !looks_like_option(file) => {
                            index += 1;
                            selected_file(file)?
                        }
                        _ => KeySelection::DefaultFile,
                    })
                }
                'h' | '?' => return Err(ArgsError::Help),
                'f' if force == Force::Off && key.is_some() => force = Force::AfterIdentity,
                'f' if force == Force::Off => force = Force::BeforeKeySelection,
                'f' => {}
                'n' => dry_run = true,
                'x' => trace = true,
                's' => return Err(ArgsError::Unsupported(flag)),
                _ => return Err(illegal_option(arg, &flags[at..])),
            }
        }
    }
    let mut rest = args[index.min(args.len())..].iter();
    let destination = rest.next().ok_or(ArgsError::NoDestination)?.clone();
    let extra: Vec<OsString> = rest.cloned().collect();
    if !extra.is_empty() {
        return Err(ArgsError::TooManyArguments(extra));
    }
    Ok(Invocation {
        destination,
        key: key.unwrap_or(KeySelection::Unspecified),
        port,
        ssh_options,
        force,
        dry_run,
        target,
        trace,
        target_os,
    })
}

fn bytes_of(argument: &OsStr) -> Result<&[u8], ArgsError> {
    os_bytes::as_bytes(argument).ok_or_else(|| ArgsError::NotUnicode(argument.to_os_string()))
}

/// The string made of `part`, bytes cut out of `argument`.
fn part_of(argument: &OsStr, part: &[u8]) -> Result<OsString, ArgsError> {
    os_bytes::from_bytes(part.to_vec())
        .ok_or_else(|| ArgsError::NotUnicode(argument.to_os_string()))
}

/// `value`, which `argument` holds, as text.
fn text(value: OsString, argument: &OsStr) -> Result<String, ArgsError> {
    value
        .into_string()
        .map_err(|_| ArgsError::NotUnicode(argument.to_os_string()))
}

/// The error for the option letter that `rest`, the end of `argument`, starts with:
/// the letter is a whole character, not its first byte.
fn illegal_option(argument: &OsStr, rest: &[u8]) -> ArgsError {
    rest.utf8_chunks()
        .next()
        .and_then(|chunk| chunk.valid().chars().next())
        .map_or_else(
            || ArgsError::NotUnicode(argument.to_os_string()),
            ArgsError::IllegalOption,
        )
}

/// For the long option `name`: `Some(None)` when `arg` is the option alone, so its value is the
/// next argument, and `Some(Some(value))` when the value is attached with `=`.
fn long_value<'a>(arg: &'a [u8], name: &[u8]) -> Option<Option<&'a [u8]>> {
    let rest = arg.strip_prefix(name)?;
    if rest.is_empty() {
        Some(None)
    } else {
        rest.strip_prefix(b"=").map(Some)
    }
}

fn shell_family(value: Option<String>) -> Result<ShellFamily, ArgsError> {
    match value.as_deref() {
        Some("unix") => Ok(ShellFamily::UnixLike),
        Some("windows") => Ok(ShellFamily::Windows),
        _ => Err(ArgsError::InvalidTargetOs(value.map(OsString::from))),
    }
}

/// The files `-i file` names: the public key file, with `.pub` added when absent, and the private key file without it.
fn selected_file(identity: &OsStr) -> Result<KeySelection, ArgsError> {
    let bytes = bytes_of(identity)?;
    let private_key = part_of(identity, bytes.strip_suffix(b".pub").unwrap_or(bytes))?;
    let mut public_key = private_key.clone();
    public_key.push(".pub");
    Ok(KeySelection::File {
        public_key: PathBuf::from(public_key),
        private_key: PathBuf::from(private_key),
    })
}

/// Upstream's test for an argument that `-i` must not take as its file: `-` followed by
/// one of upstream's option letters or `-`.
fn looks_like_option(arg: &OsStr) -> bool {
    matches!(
        os_bytes::as_bytes(arg),
        Some([b'-', letter, ..]) if b"iopFtfnsxh?-".contains(letter)
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    fn args(list: &[&str]) -> Vec<OsString> {
        list.iter().map(OsString::from).collect()
    }

    fn port(parsed: &Invocation) -> Option<&str> {
        parsed.port.as_deref().and_then(OsStr::to_str)
    }

    fn parse_plain(given: &[OsString]) -> Result<Invocation, ArgsError> {
        parse(given, &|_| false)
    }

    fn selecting(destination: &str, key: KeySelection) -> Invocation {
        Invocation {
            destination: destination.into(),
            key,
            port: None,
            ssh_options: Vec::new(),
            force: Force::Off,
            dry_run: false,
            target: None,
            trace: false,
            target_os: None,
        }
    }

    fn invocation(destination: &str, key: &str) -> Invocation {
        selecting(
            destination,
            KeySelection::File {
                public_key: PathBuf::from(format!("{key}.pub")),
                private_key: PathBuf::from(key),
            },
        )
    }

    #[test]
    fn p01_identity_without_pub_suffix_gets_it() {
        assert_eq!(
            parse_plain(&args(&["-i", "k", "host"])),
            Ok(invocation("host", "k"))
        );
    }

    #[test]
    fn p02_identity_with_pub_suffix_keeps_it() {
        assert_eq!(
            parse_plain(&args(&["-i", "k.pub", "user@host"])),
            Ok(invocation("user@host", "k"))
        );
    }

    #[test]
    fn p03_port_as_separate_argument() {
        let parsed = parse_plain(&args(&["-p", "2222", "-i", "k", "h"])).unwrap();
        assert_eq!(port(&parsed), Some("2222"));
    }

    #[test]
    fn p04_port_attached() {
        let parsed = parse_plain(&args(&["-p2222", "-i", "k", "h"])).unwrap();
        assert_eq!(port(&parsed), Some("2222"));
    }

    #[test]
    fn p05_o_and_f_keep_their_order() {
        let parsed = parse_plain(&args(&[
            "-o", "A=1", "-F", "cfg", "-o", "B=2", "-i", "k", "h",
        ]))
        .unwrap();
        assert_eq!(
            parsed.ssh_options,
            vec![
                SshOption::Option("A=1".into()),
                SshOption::Config("cfg".into()),
                SshOption::Option("B=2".into()),
            ]
        );
    }

    #[test]
    fn p06_option_value_attached() {
        let parsed = parse_plain(&args(&["-oA=1", "-Fcfg", "-i", "k", "h"])).unwrap();
        assert_eq!(
            parsed.ssh_options,
            vec![
                SshOption::Option("A=1".into()),
                SshOption::Config("cfg".into())
            ]
        );
    }

    #[test]
    fn p07_no_destination() {
        assert_eq!(
            parse_plain(&args(&["-p", "22"])),
            Err(ArgsError::NoDestination)
        );
        assert_eq!(parse_plain(&args(&[])), Err(ArgsError::NoDestination));
    }

    #[test]
    fn p08_too_many_arguments() {
        assert_eq!(
            parse_plain(&args(&["-i", "k", "a", "b"])),
            Err(ArgsError::TooManyArguments(args(&["b"])))
        );
    }

    #[test]
    fn p09_value_missing_at_the_end() {
        assert_eq!(
            parse_plain(&args(&["-i", "k", "-p"])),
            Err(ArgsError::MissingValue('p'))
        );
        assert_eq!(
            parse_plain(&args(&["-o"])),
            Err(ArgsError::MissingValue('o'))
        );
    }

    #[test]
    fn p10_help() {
        assert_eq!(parse_plain(&args(&["-h"])), Err(ArgsError::Help));
        assert_eq!(parse_plain(&args(&["-?"])), Err(ArgsError::Help));
    }

    #[test]
    fn p11_later_stage_options_are_unsupported() {
        assert_eq!(
            parse_plain(&args(&["-s", "-i", "k", "h"])),
            Err(ArgsError::Unsupported('s'))
        );
    }

    #[test]
    fn p12_unknown_option() {
        assert_eq!(
            parse_plain(&args(&["-z", "-i", "k", "h"])),
            Err(ArgsError::IllegalOption('z'))
        );
    }

    #[test]
    fn p13_double_dash_ends_options() {
        assert_eq!(
            parse_plain(&args(&["-i", "k", "--", "host"])),
            Ok(invocation("host", "k"))
        );
    }

    #[test]
    fn p14_identity_before_an_option_selects_the_default_file() {
        let mut expected = selecting("h", KeySelection::DefaultFile);
        expected.port = Some("22".into());
        assert_eq!(parse_plain(&args(&["-i", "-p", "22", "h"])), Ok(expected));
    }

    #[test]
    fn p15_options_stop_at_the_destination() {
        assert_eq!(
            parse_plain(&args(&["host", "-i", "k"])),
            Err(ArgsError::TooManyArguments(args(&["-i", "k"])))
        );
    }

    #[test]
    fn p16_without_identity_the_key_is_unspecified() {
        assert_eq!(
            parse_plain(&args(&["host"])),
            Ok(selecting("host", KeySelection::Unspecified))
        );
    }

    #[test]
    fn p17_grouped_flags_report_the_first_unsupported() {
        assert_eq!(
            parse_plain(&args(&["-fs", "-i", "k", "h"])),
            Err(ArgsError::Unsupported('s'))
        );
    }

    #[test]
    fn p18_repeated_identity_is_an_error() {
        assert_eq!(
            parse_plain(&args(&["-i", "a", "-i", "b", "h"])),
            Err(ArgsError::RepeatedIdentity)
        );
    }

    #[test]
    fn p19_identity_followed_only_by_the_destination_selects_the_default_file() {
        assert_eq!(
            parse_plain(&args(&["-i", "host"])),
            Ok(selecting("host", KeySelection::DefaultFile))
        );
        let mut expected = selecting("k.pub", KeySelection::DefaultFile);
        expected.port = Some("22".into());
        assert_eq!(
            parse_plain(&args(&["-p", "22", "-i", "k.pub"])),
            Ok(expected)
        );
    }

    #[test]
    fn p20_identity_takes_a_dash_argument_that_is_not_an_option_letter() {
        assert_eq!(
            parse_plain(&args(&["-i", "-mykey", "host"])),
            Ok(invocation("host", "-mykey"))
        );
        assert_eq!(
            parse_plain(&args(&["-i", "-", "host"])),
            Ok(invocation("host", "-"))
        );
    }

    #[test]
    fn p21_identity_has_no_file_before_an_upstream_option_letter() {
        for letter in ['i', 'o', 'p', 'F', 't', 'f', 'n', 's', 'x', 'h', '?', '-'] {
            let parsed = parse_plain(&args(&["-i", &format!("-{letter}k"), "h"]));
            assert!(
                !matches!(
                    parsed,
                    Ok(Invocation {
                        key: KeySelection::File { .. },
                        ..
                    })
                ),
                "letter {letter}: {parsed:?}"
            );
        }
        let mut expected = selecting("h", KeySelection::DefaultFile);
        expected.ssh_options = vec![SshOption::Option("k".into())];
        assert_eq!(parse_plain(&args(&["-i", "-ok", "h"])), Ok(expected));
    }

    #[test]
    fn p22_unknown_long_option_is_named_whole() {
        assert_eq!(
            parse_plain(&args(&["--verbose", "h"])),
            Err(ArgsError::Unknown("--verbose".into()))
        );
    }

    #[test]
    fn p23_a_last_argument_naming_a_key_file_is_a_missing_hostname() {
        let names_a_key_file = |argument: &OsStr| {
            assert_eq!(argument, "k.pub");
            true
        };
        assert_eq!(
            parse(&args(&["-i", "k.pub"]), &names_a_key_file),
            Err(ArgsError::MissingHostname("k.pub".into()))
        );
    }

    #[test]
    fn p24_double_dash_after_identity_makes_a_key_file_the_destination() {
        assert_eq!(
            parse(&args(&["-i", "--", "k.pub"]), &|_| true),
            Ok(selecting("k.pub", KeySelection::DefaultFile))
        );
    }

    #[test]
    fn p25_identity_as_the_only_argument_leaves_no_destination() {
        assert_eq!(parse_plain(&args(&["-i"])), Err(ArgsError::NoDestination));
    }

    #[test]
    fn p26_force_is_off_unless_given() {
        assert_eq!(
            parse_plain(&args(&["-i", "k", "h"])).unwrap().force,
            Force::Off
        );
    }

    #[test]
    fn p27_force_before_identity_or_without_it_precedes_the_key_selection() {
        for given in [
            args(&["-f", "-i", "k", "h"]),
            args(&["-fi", "k", "h"]),
            args(&["-f", "h"]),
            args(&["-f", "-i", "h"]),
            args(&["-f", "-i", "k", "-f", "h"]),
        ] {
            let parsed = parse_plain(&given).unwrap();
            assert_eq!(parsed.force, Force::BeforeKeySelection, "{given:?}");
        }
    }

    #[test]
    fn p28_force_only_after_identity_follows_the_key_selection() {
        for given in [
            args(&["-i", "k", "-f", "h"]),
            args(&["-i", "-f", "h"]),
            args(&["-i", "k", "-f", "-f", "h"]),
        ] {
            let parsed = parse_plain(&given).unwrap();
            assert_eq!(parsed.force, Force::AfterIdentity, "{given:?}");
        }
        assert_eq!(
            parse_plain(&args(&["-i", "k", "-f", "h"])).unwrap().key,
            invocation("h", "k").key
        );
    }

    #[test]
    fn p29_dry_run_is_off_unless_given() {
        assert!(!parse_plain(&args(&["-i", "k", "h"])).unwrap().dry_run);
    }

    #[test]
    fn p30_dry_run_alone_or_grouped_leaves_the_rest_unchanged() {
        assert_eq!(
            parse_plain(&args(&["-n", "-i", "k", "h"])),
            Ok(Invocation {
                dry_run: true,
                ..invocation("h", "k")
            })
        );
        let grouped = parse_plain(&args(&["-fn", "-i", "k", "h"])).unwrap();
        assert!(grouped.dry_run);
        assert_eq!(grouped.force, Force::BeforeKeySelection);
    }

    #[test]
    fn p31_target_is_none_unless_given() {
        assert_eq!(parse_plain(&args(&["-i", "k", "h"])).unwrap().target, None);
    }

    #[test]
    fn p32_target_as_separate_or_attached_argument_is_taken_as_given() {
        for (given, expected) in [
            (
                args(&["-t", "keys/my file", "-i", "k", "h"]),
                "keys/my file",
            ),
            (args(&["-tkeys/x", "-i", "k", "h"]), "keys/x"),
            (args(&["-ft", "-n", "-i", "k", "h"]), "-n"),
            (args(&["-t", "a\nb", "h"]), "a\nb"),
        ] {
            let parsed = parse_plain(&given).unwrap();
            assert_eq!(parsed.target.as_deref(), Some(expected), "{given:?}");
        }
    }

    #[test]
    fn p33_target_without_a_value_is_reported_as_getopts_does() {
        assert_eq!(
            parse_plain(&args(&["-i", "k", "-t"])),
            Err(ArgsError::MissingValue('t'))
        );
    }

    #[test]
    fn p34_a_later_target_replaces_an_earlier_one_as_upstream() {
        let parsed = parse_plain(&args(&["-t", "a", "-t", "b", "h"])).unwrap();
        assert_eq!(parsed.target.as_deref(), Some("b"));
    }

    #[test]
    fn p35_trace_is_off_unless_given() {
        assert!(!parse_plain(&args(&["-i", "k", "h"])).unwrap().trace);
    }

    #[test]
    fn p36_trace_alone_or_grouped_leaves_the_rest_unchanged() {
        assert_eq!(
            parse_plain(&args(&["-x", "-i", "k", "h"])),
            Ok(Invocation {
                trace: true,
                ..invocation("h", "k")
            })
        );
        let grouped = parse_plain(&args(&["-fnx", "-t", "a", "h"])).unwrap();
        assert!(grouped.trace);
        assert!(grouped.dry_run);
        assert_eq!(grouped.force, Force::BeforeKeySelection);
        assert_eq!(grouped.target.as_deref(), Some("a"));
    }

    #[test]
    fn p37_target_os_is_unset_unless_given() {
        assert_eq!(parse_plain(&args(&["h"])).unwrap().target_os, None);
    }

    #[test]
    fn p38_target_os_as_separate_or_attached_argument() {
        let separate = parse_plain(&args(&["--target-os", "windows", "h"])).unwrap();
        assert_eq!(separate.target_os, Some(ShellFamily::Windows));
        assert_eq!(separate.destination, "h");
        let attached = parse_plain(&args(&["--target-os=unix", "h"])).unwrap();
        assert_eq!(attached.target_os, Some(ShellFamily::UnixLike));
    }

    #[test]
    fn p39_target_os_leaves_the_other_options_unchanged() {
        let given = parse_plain(&args(&["-n", "--target-os", "unix", "-p", "2222", "h"])).unwrap();
        assert!(given.dry_run);
        assert_eq!(port(&given), Some("2222"));
        assert_eq!(given.target_os, Some(ShellFamily::UnixLike));
    }

    #[test]
    fn p40_a_later_target_os_replaces_an_earlier_one() {
        let given =
            parse_plain(&args(&["--target-os=windows", "--target-os", "unix", "h"])).unwrap();
        assert_eq!(given.target_os, Some(ShellFamily::UnixLike));
    }

    #[test]
    fn p41_target_os_other_than_unix_or_windows_is_rejected() {
        for value in ["linux", "Windows", ""] {
            assert_eq!(
                parse_plain(&args(&[&format!("--target-os={value}"), "h"])),
                Err(ArgsError::InvalidTargetOs(Some(value.into())))
            );
        }
        assert_eq!(
            parse_plain(&args(&["--target-os", "h"])),
            Err(ArgsError::InvalidTargetOs(Some("h".into())))
        );
    }

    #[test]
    fn p42_target_os_without_a_value_is_rejected() {
        assert_eq!(
            parse_plain(&args(&["--target-os"])),
            Err(ArgsError::InvalidTargetOs(None))
        );
    }

    #[test]
    fn p43_other_long_options_stay_unknown() {
        for option in ["--target", "--target-os-x=unix", "--help"] {
            assert_eq!(
                parse_plain(&args(&[option, "h"])),
                Err(ArgsError::Unknown(option.into()))
            );
        }
    }

    #[test]
    fn p44_a_later_port_replaces_an_earlier_one() {
        let parsed = parse_plain(&args(&["-p", "22", "-p2222", "h"])).unwrap();
        assert_eq!(port(&parsed), Some("2222"));
    }

    #[test]
    fn p45_a_lone_dash_ends_the_options_and_is_the_destination() {
        let parsed = parse_plain(&args(&["-"])).unwrap();
        assert_eq!(parsed.destination, "-");
        assert_eq!(
            parse_plain(&args(&["-", "h"])),
            Err(ArgsError::TooManyArguments(args(&["h"])))
        );
    }

    #[test]
    fn p46_a_multibyte_illegal_option_is_named_by_its_whole_character() {
        for given in ["-\u{e9}", "-n\u{540d}x"] {
            let letter = given.chars().find(|c| !c.is_ascii()).unwrap();
            assert_eq!(
                parse_plain(&args(&[given, "h"])),
                Err(ArgsError::IllegalOption(letter))
            );
        }
    }

    #[cfg(unix)]
    fn not_utf8(before: &str, after: &str) -> OsString {
        let bytes = [before.as_bytes(), b"\xFF", after.as_bytes()].concat();
        std::os::unix::ffi::OsStringExt::from_vec(bytes)
    }

    #[cfg(unix)]
    #[test]
    fn p47_bytes_that_are_not_utf8_are_kept_in_every_value_passed_to_ssh() {
        let given = [
            not_utf8("-p", ""),
            "-o".into(),
            not_utf8("A=", ""),
            not_utf8("-F", "cfg"),
            "-i".into(),
            not_utf8("k", ".pub"),
            not_utf8("u@", "h"),
        ];
        assert_eq!(
            parse_plain(&given),
            Ok(Invocation {
                port: Some(not_utf8("", "")),
                ssh_options: vec![
                    SshOption::Option(not_utf8("A=", "")),
                    SshOption::Config(not_utf8("", "cfg")),
                ],
                ..selecting_file(
                    not_utf8("u@", "h"),
                    not_utf8("k", ".pub"),
                    not_utf8("k", "")
                )
            })
        );
    }

    #[cfg(unix)]
    fn selecting_file(destination: OsString, public: OsString, private: OsString) -> Invocation {
        Invocation {
            destination,
            ..selecting(
                "",
                KeySelection::File {
                    public_key: public.into(),
                    private_key: private.into(),
                },
            )
        }
    }

    #[cfg(unix)]
    #[test]
    fn p48_a_text_value_or_an_option_letter_that_is_not_utf8_names_the_whole_argument() {
        for given in [
            vec![not_utf8("-t", "")],
            vec!["-t".into(), not_utf8("a", "")],
            vec![not_utf8("--target-os=", "")],
            vec!["--target-os".into(), not_utf8("unix", "")],
            vec![not_utf8("-n", "")],
        ] {
            let holder = given.last().unwrap().clone();
            let given = [given, args(&["h"])].concat();
            assert_eq!(parse_plain(&given), Err(ArgsError::NotUnicode(holder)));
        }
    }
}
