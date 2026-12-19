# How we would like patches made

## Size and scope of a fix
- Narrow: change the faulty function and what it needs, with no refactoring in the same patch.
- Keep the messages, the exit statuses and the options as they are unless the fault is in one of them.

## Code style
- Few comments: a comment only where a name cannot say it. A function's contract goes in its doc comment.
- Format with `cargo fmt --all`; the code must pass `cargo clippy --locked --all-targets -- -D warnings`.
- No new dependencies.

## Tests
- Add a unit test in the `tests` module of the file that holds the fault, named with the next free number of that module, and check that it fails without the fix.

## Branch and commit message
- Against `main`. The subject is a short summary in the imperative; the body says why the change was made in one or two sentences.
- A commit that changes `src/` ends with the trailer `Behavior: changed` or `Behavior: unchanged`.
