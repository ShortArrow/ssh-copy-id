# User Actions and Expected Outcomes

English | no Japanese counterpart yet

[Design](design.md) | [Differences from upstream](compatibility.md) | [Validation plan](validation.md)

This table lists what a user of `ssh-copy-id` can do and what they expect to
happen, one row per action in a state that changes the outcome. Each row reads
as Given / When / Then from the user's side. The *Pinned by* column names the
tests that fail when the row stops holding; a row with `none` is not pinned.
The *Differs* column says whether the behavior seen today differs from Then:
`no` means a pinning test asserts exactly the Then, `yes` means it asserts
something else, and `unknown` means nothing pins the row.

Each test is cited as `path::name`, the file under `src/` or `tests/` and the
name of the test function. `scripts/check-behaviors.sh` fails when a cited
test is missing, renamed or not marked `#[test]`, when a *Pinned by* or
*Differs* cell is not one of the forms above, and when the row ids of a group
do not run from 01 without a gap or a repeat.

Rows: A 13, C 8, D 11, I 15, K 14, X 4

## Arguments

| ID | Given | When | Then | Pinned by | Differs |
| --- | --- | --- | --- | --- | --- |
| A-01 | No arguments | `ssh-copy-id` is run | Only the usage is printed, exit 1 | `src/main.rs::m06_no_destination_prints_only_the_usage`<br>`src/cli_args.rs::p07_no_destination` | no |
| A-02 | Any state | `-h` is given | Only the usage is printed | `src/main.rs::m07_help_prints_only_the_usage`<br>`src/cli_args.rs::p10_help` | no |
| A-03 | Any state | An unknown option letter or long option is given | It is named as bash `getopts` names it, with the usage | `src/main.rs::m05_unknown_long_option_is_named`<br>`src/main.rs::m08_an_unknown_letter_is_reported_as_bash_getopts_does`<br>`src/main.rs::m11_an_unsupported_option_keeps_the_stage_1_message`<br>`src/cli_args.rs::p12_unknown_option`<br>`src/cli_args.rs::p22_unknown_long_option_is_named_whole` | no |
| A-04 | Any state | An option that needs a value is last | The missing value is reported as `getopts` reports it | `src/main.rs::m09_a_missing_value_is_reported_as_bash_getopts_does`<br>`src/cli_args.rs::p09_value_missing_at_the_end`<br>`src/cli_args.rs::p33_target_without_a_value_is_reported_as_getopts_does`<br>`src/cli_args.rs::p42_target_os_without_a_value_is_rejected` | no |
| A-05 | Any state | `-i` is given twice | An error, framed by blank lines as upstream | `src/main.rs::m10_a_repeated_identity_is_framed_by_blank_lines_as_upstream`<br>`src/cli_args.rs::p18_repeated_identity_is_an_error` | no |
| A-06 | Any state | Two destinations are given | An error naming the extra arguments | `src/cli_args.rs::p08_too_many_arguments` | no |
| A-07 | Any state | The destination names a key file | A missing-hostname error suggesting `--` | `src/main.rs::m12_a_missing_hostname_suggests_the_double_dash_as_upstream`<br>`src/cli_args.rs::p23_a_last_argument_naming_a_key_file_is_a_missing_hostname`<br>`src/cli_args.rs::p24_double_dash_after_identity_makes_a_key_file_the_destination` | no |
| A-08 | Any state | `-p`, `-o`, `-F`, `-i`, `-t` take their value attached or separate | Both forms mean the same | `src/cli_args.rs::p03_port_as_separate_argument`<br>`src/cli_args.rs::p04_port_attached`<br>`src/cli_args.rs::p05_o_and_f_keep_their_order`<br>`src/cli_args.rs::p06_option_value_attached`<br>`src/cli_args.rs::p32_target_as_separate_or_attached_argument_is_taken_as_given`<br>`src/cli_args.rs::p38_target_os_as_separate_or_attached_argument` | no |
| A-09 | Any state | `-o`/`-F` are repeated | They keep their order | `src/cli_args.rs::p05_o_and_f_keep_their_order` | no |
| A-10 | Any state | `-s` is given | The unsupported-option message of this release | `src/cli_args.rs::p11_later_stage_options_are_unsupported`<br>`src/main.rs::m11_an_unsupported_option_keeps_the_stage_1_message` | no |
| A-11 | Any state | `--target-os` is anything but `unix` or `windows` | The accepted values are named | `src/cli_args.rs::p41_target_os_other_than_unix_or_windows_is_rejected`<br>`src/main.rs::m17_an_invalid_target_os_names_the_accepted_values` | no |
| A-12 | Any state | `-f`, `-n`, `-x` stand alone or grouped | Each takes effect; the rest is unchanged | `src/cli_args.rs::p26_force_is_off_unless_given`<br>`src/cli_args.rs::p27_force_before_identity_or_without_it_precedes_the_key_selection`<br>`src/cli_args.rs::p28_force_only_after_identity_follows_the_key_selection`<br>`src/cli_args.rs::p29_dry_run_is_off_unless_given`<br>`src/cli_args.rs::p30_dry_run_alone_or_grouped_leaves_the_rest_unchanged`<br>`src/cli_args.rs::p35_trace_is_off_unless_given`<br>`src/cli_args.rs::p36_trace_alone_or_grouped_leaves_the_rest_unchanged` | no |
| A-13 | Any state | The destination or a `-t` target path starts with a dash, or is `-` | The destination reaches `ssh` after `--`; the target path names a file to append to, as it does for any other name | `src/app.rs::a72_a_destination_starting_with_a_dash_reaches_ssh_after_double_dash`<br>`src/remote_script.rs::s47_target_paths_starting_with_a_dash_are_operands`<br>`src/remote_script.rs::s57_a_target_file_named_dash_is_a_file_and_not_the_input`<br>`src/remote_script.rs::s58_a_failed_write_to_a_target_named_dash_is_rolled_back_and_every_key_fails` | no |

## Key selection

| ID | Given | When | Then | Pinned by | Differs |
| --- | --- | --- | --- | --- | --- |
| K-01 | A readable `.pub` and its private key | `-i file` | That key is installed | `src/app.rs::a02_missing_key_is_installed_and_verified`<br>`tests/unix_destination.rs::i1_requirement_2_installs_into_a_missing_file_and_the_key_logs_in` | no |
| K-02 | `-i` without a `.pub` suffix | The run starts | The suffix is added | `src/cli_args.rs::p01_identity_without_pub_suffix_gets_it` | no |
| K-03 | No `-i`, no agent keys | The run starts | The newest `id_*.pub` with a private key is installed | `src/app.rs::b01_without_identity_the_newest_default_key_file_is_installed`<br>`tests/unix_destination.rs::i20_without_identity_or_agent_the_default_key_file_is_installed` | no |
| K-04 | No `-i`, an agent that holds keys | The run starts | The agent's keys are installed together, each checked alone | `src/app.rs::c01_without_identity_the_agent_keys_are_installed_together`<br>`src/app.rs::c02_each_agent_key_is_checked_alone_from_its_own_file_in_the_scratch_directory`<br>`tests/unix_destination.rs::i22_d20_agent_keys_are_checked_alone_and_only_the_missing_one_is_appended` | no |
| K-05 | No `-i`, no agent keys, no default file | The run starts | `No identities found`, exit 1, nothing installed | `src/app.rs::b05_no_identity_and_no_default_key_file_finds_no_identities_as_upstream` | no |
| K-06 | `-i` names a file that does not exist | The run starts | The file is named, exit 1, no connection | `src/app.rs::a13_unreadable_key_file_exits_1`<br>`src/app.rs::a54_a_missing_public_key_is_reported_as_upstream` | no |
| K-07 | The private key of the selected key is missing | Without `-f` | Stops before any connection, names the private key | `src/app.rs::a14_missing_private_key_stops_before_any_connection`<br>`src/app.rs::a26_unreadable_private_key_stops_before_any_connection`<br>`src/app.rs::a52_a_missing_private_key_is_reported_as_upstream_with_the_f_hint`<br>`src/app.rs::a53_an_unreadable_private_key_names_the_reason` | no |
| K-08 | The key file holds two keys | The run starts | Stops before any connection, says it holds 2 keys | `src/app.rs::a12_more_than_one_key_stops_before_any_connection`<br>`src/app.rs::d05_force_still_rejects_a_key_file_with_two_keys` | no |
| K-09 | The key file holds only a comment or is empty | `-i file` | `No identities found in '<file>'`, no connection | `src/app.rs::g01_given_a_key_file_with_no_key_when_installing_then_it_stops_before_connecting`<br>`src/key_input.rs::a21_empty_input`<br>`src/key_input.rs::a22_only_comment_and_blank` | no |
| K-10 | The key file holds a private key | Also with `-f` | Rejected before any connection | `src/app.rs::a08_private_key_input_stops_before_any_connection`<br>`src/app.rs::d04_force_still_rejects_private_key_input` | no |
| K-11 | The key file has a NUL, a stray CR, a bad line or a BOM mid-file | The run starts | Rejected with the line number before any connection | `src/app.rs::a74_a_nul_byte_or_an_inner_carriage_return_in_the_key_file_stops_before_any_connection`<br>`src/key_input.rs::a05_bom_not_at_start_is_malformed`<br>`src/key_input.rs::a14_nul_byte`<br>`src/key_input.rs::a15_standalone_cr`<br>`src/key_input.rs::a17_plain_words_are_malformed` | no |
| K-12 | The key file starts with a BOM or has CRLF lines | The run starts | The BOM is removed; CRLF lines are sent as given | `src/key_input.rs::a04_leading_bom_is_removed`<br>`src/key_input.rs::a02_crlf_is_sent_as_given`<br>`tests/unix_destination.rs::i35_a_crlf_key_file_is_sent_as_given_and_the_key_logs_in`<br>`tests/openwrt_destination.rs::o6_a_crlf_key_file_is_sent_as_given_and_the_key_logs_in` | no |
| K-13 | The key is a certificate, including the post-quantum types `ssh-mldsa44-ed25519-cert` and `ssh-mldsa87-p384-cert` whose names end in `-cert` alone | The run starts | It is installed without a check | `src/app.rs::a49_a_certificate_is_installed_without_probing`<br>`src/app.rs::d08_force_installs_a_certificate_without_a_warning`<br>`src/installed_check.rs::e08_a_post_quantum_certificate_type_without_the_vendor_suffix_is_a_certificate`<br>`src/installed_check.rs::e09_a_post_quantum_certificate_after_options_is_a_certificate` | no |
| K-14 | `-i` with `~` or `\` in the path | The run starts | `~` is expanded with the home directory | `src/app.rs::a20_tilde_in_identity_is_expanded_with_home`<br>`src/app.rs::a76_tilde_and_backslash_in_identity_is_expanded_with_home` | no |

## Installing

| ID | Given | When | Then | Pinned by | Differs |
| --- | --- | --- | --- | --- | --- |
| I-01 | The key is not installed, `authorized_keys` is missing | The run starts | The directory and file are created private, the key is added and verified | `src/app.rs::a02_missing_key_is_installed_and_verified`<br>`src/remote_script.rs::s02_missing_directory_and_file_are_created`<br>`src/remote_script.rs::s09_new_directory_and_file_are_private`<br>`tests/unix_destination.rs::i1_requirement_2_installs_into_a_missing_file_and_the_key_logs_in` | no |
| I-02 | The key is already installed | The run is repeated | Nothing is written, "skipped" is reported | `src/app.rs::a01_installed_key_is_skipped_without_writing`<br>`tests/unix_destination.rs::i2_requirement_1_a_second_run_adds_nothing` | no |
| I-03 | Another key logs in, the selected one is not installed | The run starts | The check is inconclusive; installs with a warning | `src/app.rs::a03_another_candidate_makes_the_check_inconclusive_and_installs`<br>`tests/unix_destination.rs::i3_requirement_1_success_with_another_key_is_not_taken_as_installed` | no |
| I-04 | The file lacks a final newline or is empty | The key is added | A newline is added first only if the file has content | `src/remote_script.rs::s04_missing_final_newline_is_added_before_the_key`<br>`src/remote_script.rs::s03_empty_file_gets_the_key`<br>`tests/unix_destination.rs::i4_requirement_2_appends_after_a_missing_final_newline`<br>`tests/unix_destination.rs::i9_requirement_2_an_empty_file_gets_no_leading_newline` | no |
| I-05 | `-f` | The run starts | The key is installed without any check or verification | `src/app.rs::d01_force_installs_without_any_check_or_verification`<br>`tests/unix_destination.rs::i23_requirement_5_force_before_identity_installs_from_the_public_key_alone`<br>`tests/unix_destination.rs::i24_requirement_5_force_after_identity_appends_an_installed_key_again` | no |
| I-06 | `-n` | The run starts | The check runs, the missing keys are listed, nothing is written | `src/app.rs::f01_dry_run_checks_and_lists_the_remaining_key_without_installing`<br>`tests/unix_destination.rs::i25_requirement_4_dry_run_checks_lists_the_key_and_creates_nothing`<br>`tests/unix_destination.rs::i26_requirement_4_dry_run_leaves_an_existing_file_and_its_modes_unchanged` | no |
| I-07 | `-n -f` | The run starts | No connection is made, the key is listed | `src/app.rs::f03_dry_run_with_force_runs_no_ssh_and_lists_the_key`<br>`tests/unix_destination.rs::i28_requirement_4_dry_run_with_force_makes_no_connection` | no |
| I-08 | The key file has comments and blank lines | The run starts | They are written too, only keys are numbered | `src/app.rs::a25_comment_and_blank_lines_are_sent_but_only_keys_are_counted`<br>`src/remote_script.rs::s17_comment_and_blank_lines_are_written_but_not_counted`<br>`tests/unix_destination.rs::i15_d18_lines_are_trimmed_trailing_blanks_dropped_and_only_the_key_is_counted` | no |
| I-09 | `-t path` | The run starts | The key goes to that file, parents created private, an existing parent keeps its mode | `tests/unix_destination.rs::i29_target_relative_to_home_in_a_new_directory_is_created_private`<br>`tests/unix_destination.rs::i30_d03_target_in_an_existing_shared_directory_leaves_its_mode_unchanged`<br>`src/remote_script.rs::s43_missing_parents_of_a_relative_target_are_created_private`<br>`src/remote_script.rs::s44_existing_shared_parent_of_an_absolute_target_keeps_its_mode` | no |
| I-10 | `-t` path holds quotes, spaces, `!`, `$` | The run starts | It is data, never code | `tests/unix_destination.rs::i31_d11_target_with_a_quote_and_an_exclamation_mark_is_data_under_tcsh`<br>`src/remote_script.rs::s07_path_with_quote_and_space_is_data`<br>`src/remote_script.rs::s38_target_path_with_shell_syntax_is_data`<br>`src/remote_script.rs::s39_target_path_with_double_quote_backslash_cr_and_blanks_is_data` | no |
| I-11 | `-t` path holds a line feed | The run starts | Stops before anything runs | `src/app.rs::t01_a_target_holding_a_line_feed_stops_before_anything_runs`<br>`src/remote_script.rs::s42_a_target_path_must_be_one_line` | no |
| I-12 | `-x` | The run starts | Each client command is printed before it runs | `src/app.rs::x01_trace_prints_each_ssh_command_before_it_runs`<br>`tests/unix_destination.rs::i34_d14_trace_prints_the_client_commands_and_the_remote_script` | no |
| I-13 | Several agent keys, one rejected on verification | The run finishes | The warning names the key | `src/app.rs::c12_several_agent_keys_name_the_key_in_a_check_warning`<br>`src/app.rs::c15_several_agent_keys_name_the_key_in_a_rejected_verification` | no |
| I-14 | The destination OS is not known | Without `--target-os` | The shell family is detected once more before writing | `src/app.rs::a63_the_shell_family_is_detected_just_before_writing`<br>`src/app.rs::a66_a_detected_windows_destination_gets_the_windows_command`<br>`src/app.rs::a64_a_reply_without_a_windows_form_gets_the_unix_command` | no |
| I-15 | The written key is not accepted on verification | The run finishes | A warning, exit 0, the reason is named | `src/app.rs::a07_rejected_verification_warns_but_exits_0`<br>`src/app.rs::t09_a_rejected_verification_after_target_names_the_server_setting`<br>`src/app.rs::t10_a_rejected_verification_without_target_names_the_permissions` | no |

## Destination states that change the outcome

| ID | Given | When | Then | Pinned by | Differs |
| --- | --- | --- | --- | --- | --- |
| D-01 | `authorized_keys` cannot be read or written | The run starts | Nothing is written, the key is reported failed | `src/remote_script.rs::s10_unwritable_file_is_left_unchanged_and_reported`<br>`src/remote_script.rs::s12_unreadable_nonempty_file_is_not_written`<br>`tests/unix_destination.rs::i5_requirement_3_an_unwritable_file_is_kept_and_reported`<br>`tests/unix_destination.rs::i10_requirement_3_an_unreadable_file_is_not_written`<br>`tests/windows_destination.rs::v04_requirement_3_an_unwritable_file_is_kept_and_reported` | no |
| D-02 | The target is a FIFO or a directory | The run starts | Not written, no hang | `src/remote_script.rs::s16_fifo_target_is_not_opened`<br>`tests/unix_destination.rs::i16_d16_a_fifo_target_is_not_written_and_does_not_hang`<br>`src/windows_script.rs::w11_a_directory_as_the_target_gets_nothing_written` | no |
| D-03 | `~/.ssh` is a regular file | The run starts | Nothing is written, the key is reported failed, the file is untouched | `src/remote_script.rs::g02_given_ssh_is_a_file_when_installing_then_the_key_fails_and_the_file_is_kept` | no |
| D-04 | The home directory cannot be entered | The run starts | Nothing is written | `src/remote_script.rs::s35_home_that_cannot_be_entered_gets_nothing_written` | no |
| D-05 | The disk fills during the write | The run is under way | The partial line is removed; the report says what stayed | `src/remote_script.rs::s19_partly_written_key_is_rolled_back`<br>`tests/unix_destination.rs::i17_d17_a_write_cut_short_by_a_full_filesystem_is_rolled_back`<br>`src/app.rs::a50_partial_summary_for_the_one_key_exits_1_without_verifying`<br>`src/app.rs::a29_unconfirmed_rollback_exits_1_and_asks_to_check_the_file` | no |
| D-06 | Another writer appends during the run | The run is under way | Their line is kept, the outcome is `uncertain` when the rollback cannot be confirmed | `src/remote_script.rs::s28_concurrent_append_is_not_truncated`<br>`src/remote_script.rs::s32_small_concurrent_append_before_a_partly_written_key_is_not_truncated`<br>`tests/openwrt_destination.rs::o5_d17_a_line_another_writer_appended_is_kept`<br>`src/windows_script.rs::w22_another_writer_s_line_is_kept_and_the_outcome_is_uncertain` | no |
| D-07 | The target is a symlink to a regular file | The run starts | The key is appended to the file the link points to; the link stays | `src/remote_script.rs::g03_given_the_target_is_a_symlink_when_installing_then_the_file_it_points_to_gets_the_key` | no |
| D-08 | A Windows default shell (`cmd`, Windows PowerShell, `pwsh`) | The run starts | The key is installed and logs in | `tests/windows_destination.rs::v01_requirement_2_installs_into_a_missing_file_and_the_key_logs_in`<br>`src/windows_script.rs::w06_missing_directory_and_file_are_created` | no |
| D-09 | An administrator on Windows | The run starts | The shared administrators file is used, its ACL kept | `tests/windows_destination.rs::v07_an_administrator_s_key_is_appended_to_the_shared_file_whose_acl_is_kept`<br>`tests/windows_destination.rs::v08_a_missing_shared_file_is_created_for_administrators_and_system_only`<br>`src/windows_script.rs::w10_an_administrator_s_keys_go_to_the_shared_file_after_its_creation`<br>`src/windows_script.rs::w26_an_existing_shared_file_is_appended_to_without_creating_it` | no |
| D-10 | OpenWrt as `root` | The run starts | The Dropbear file is used | `tests/openwrt_destination.rs::o1_root_without_target_gets_the_key_in_the_dropbear_file_and_it_logs_in`<br>`src/remote_script.rs::s14_default_target_keeps_only_the_openwrt_special_case` | no |
| D-11 | A Windows path the key cannot be written to | The run starts | Nothing is written | `src/windows_script.rs::w39_a_path_that_depends_on_the_current_drive_gets_nothing_written`<br>`src/windows_script.rs::w45_a_relative_target_with_a_character_windows_forbids_gets_nothing_written`<br>`src/windows_script.rs::w47_a_read_only_target_gets_nothing_written`<br>`src/windows_script.rs::w13_a_target_that_cannot_be_read_gets_nothing_written` | no |

## Connection and authentication

| ID | Given | When | Then | Pinned by | Differs |
| --- | --- | --- | --- | --- | --- |
| C-01 | The host key changed | The run starts | Stops before writing | `src/app.rs::a04_host_key_failure_stops_before_writing`<br>`tests/unix_destination.rs::i7_requirement_8_a_host_key_mismatch_writes_nothing`<br>`tests/windows_destination.rs::v06_requirement_8_a_wrong_password_and_a_host_key_mismatch_write_nothing` | no |
| C-02 | The password is wrong | The run starts | Nothing is written | `tests/unix_destination.rs::i11_requirement_8_a_failed_password_login_writes_nothing`<br>`tests/windows_destination.rs::v06_requirement_8_a_wrong_password_and_a_host_key_mismatch_write_nothing` | no |
| C-03 | No network, or `ssh` exits 255 before any report | The run starts | Says nothing was written if authentication failed | `src/app.rs::a21_install_exit_255_without_report_says_nothing_was_written_if_auth_failed`<br>`src/app.rs::a65_a_failed_connection_stops_before_writing_without_suggesting_target_os` | no |
| C-04 | `ssh` cannot be started | The run starts | The failure is named, the scratch directory is removed | `src/app.rs::a42_the_scratch_directory_is_removed_when_ssh_fails_to_start` | no |
| C-05 | No console and no askpass | The run starts | `ssh` runs in batch mode | `src/app.rs::a09_batch_mode_only_without_console_and_askpass`<br>`tests/windows_console.rs::w01_a_console_without_a_window_runs_ssh_in_batch_mode`<br>`tests/windows_console.rs::w02_no_console_runs_ssh_in_batch_mode`<br>`src/app.rs::d11_force_still_runs_in_batch_mode_without_a_console` | no |
| C-06 | A banner forges an authentication line | The check runs | It is not taken as installed | `src/app.rs::a31_a_forged_authenticated_line_on_stderr_does_not_skip_the_key`<br>`tests/unix_destination.rs::i14_d01_a_banner_forging_publickey_authentication_is_not_taken_as_installed` | no |
| C-07 | A user configuration forces a terminal | The run starts | The installation does not hang | `src/app.rs::a16_install_puts_request_tty_before_user_options`<br>`tests/unix_destination.rs::i13_d15_a_forced_tty_does_not_hang_the_installation` | no |
| C-08 | An untested `ssh` version | The run starts | A warning, the run goes on | `src/app.rs::a10_untested_client_is_warned_about` | no |

## Interruptions

| ID | Given | When | Then | Pinned by | Differs |
| --- | --- | --- | --- | --- | --- |
| X-01 | Ctrl-C during the check | The run is under way | Exit 1, nothing written, the scratch directory removed | `src/app.rs::a45_an_interrupt_during_the_probe_stops_before_writing`<br>`src/app.rs::a46_an_interrupt_during_the_configuration_query_stops_before_writing`<br>`src/app.rs::a75_an_interrupt_during_the_version_query_stops_before_the_configuration_query`<br>`tests/interrupt.rs::i01_an_interrupt_while_ssh_runs_exits_1_and_removes_the_scratch_directory` | no |
| X-02 | Ctrl-C during the installation | The run is under way | The added keys are reported, verification is skipped | `src/app.rs::a47_an_interrupt_during_the_installation_reports_the_add_and_skips_verification`<br>`src/app.rs::d10_force_reports_an_interrupt_during_the_installation_after_the_summary` | no |
| X-03 | Ctrl-C during verification | The run is under way | Exit 1 | `src/app.rs::a48_an_interrupt_during_verification_exits_1` | no |
| X-04 | The process is killed | The run is under way | The scratch directory of that run stays | `tests/interrupt.rs::i02_a_killed_run_leaves_the_run_directory_and_the_command_directory` | no |

## Not covered

Two devices running the same install at the same time on one destination:
only the appended lines are pinned (D-06, `w32`); that both runs may add the
same key is accepted by D-01 in the compatibility table. A destination that
needs a password per connection asks again for the shell-family detection (I-14);
no test reads the prompt itself, because it comes from `ssh`.
