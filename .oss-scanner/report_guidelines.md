# How we would like reports written

## Layout and length
- Plain text, under one page, with these sections in this order: Summary, Affected code, Starting position, Reproduction, Impact, Suggested fix.
- One root cause per report. Start the title with the file the fault is in, for example `remote_script.rs: ...`.

## What every report should state
- The starting position of the attacker: the destination host, a script that passes a host name or path from an inventory, or the content of a key file. A report that needs control of the operator's own command line, environment or `~/.ssh` is not a finding.
- The function and the line, and the commit it was seen on.
- A reproduction against the sshd in the image, or a script that plays a hostile destination, with the exact commands. Say so when the faulty code is Windows-only and was reached by reading.
- What is lost if it is exploited, and who loses it: the operator's machine, the destination account, or the report that the operator relies on.

## Style
- No Markdown tables. Quote the output the command printed, not a description of it.
