# Contributing

## Branches and pull requests

`main` is the trunk and is always releasable. Every change reaches it through a
pull request from a short-lived branch, named after its issue when one exists,
such as `feat/issue-12-result-lines`; the prefixes are `feat/`, `fix/`, `docs/`,
and `ci/`. The commits pushed to `main` directly are the version-bump commit that cuts a release and, after it, commits that only fix that release's date in `CHANGELOG.md`. The reasons are recorded in the
[versioning decision](docs/design.md#versioning-and-release).

Commits are signed. A commit message states why the change was made in one or
two sentences and names any difference (`D-xx`, `O-xx`) it adds or changes. The
design documents state only the current design; see
[Documentation](#documentation).

A commit that changes `src/` ends its message with one trailer saying whether
the program behaves differently afterwards:

```text
Behavior: unchanged
```

or `Behavior: changed`. Structural and behavioral changes go in separate
commits, so each commit has one answer. A behavioral commit carries its
documentation with it: an entry under `[Unreleased]` in the
[changelog](#changelog), the documents under `docs/` that state the new
behavior, both language versions of each, and the comparison row in both
versions of the differences list for each `D-xx` or `O-xx` its message names.

## Checks

CI runs these on every pull request; run them before pushing:

```sh
cargo fmt --all --check
cargo clippy --locked --all-targets -- -D warnings
cargo test --locked
```

CI runs the Windows destination tests against the Windows runner itself. The
dockur guest is run by hand for what the runner cannot check; see
[tests/environments/windows](tests/environments/windows/README.md).

CI also runs [scripts/check-docs.sh](scripts/check-docs.sh) on a pull request.
On each of its commits other than merges, the check refuses one that changes
`src/` without a `Behavior:` trailer or declares both, one declaring
`Behavior: changed` that adds no line under `[Unreleased]` in the changelog or
changes no document under `docs/`, one whose message names a `D-xx` or `O-xx`
with no row in both language versions of the differences list, and one that
changes a document under `docs/` without its translation. It does not check
signatures, branch names or the form of a message. On the tree at the head
only, it refuses a `D-xx`, `O-xx` or `U-xx` that `src/` or a living document
mentions but no row defines in both language versions, a relative link in a
Markdown file whose file or heading is not in the tree, and a link into
`docs/records/` from a document other than `docs/README.md`,
`docs/validation.md`, `CHANGELOG.md` and the records; a link one commit adds
and a later one removes is not seen. A link here is an inline link, a
reference definition, also in a block quote or a list item, an HTML `href`, or
a URL of this repository's files on GitHub under `blob/`, `blame/`, `tree/` or
`raw/`. A relative target is read after
its backslash escapes, numeric character references and percent-encoded ASCII
are decoded; a URL is read after its percent-encoded ASCII only. A URL leads
into the records when `docs/records` is a part of its path after that word,
so a branch named `docs/records` counts as well.
Fenced and indented code blocks, inline code and HTML comments are not read.

The check reads lines rather than parsing Markdown. It is there to stop a
link made by mistake, not one written to get past it, and it misses these:

- Lines it takes for code or a comment when they are not, such as the
  indented second paragraph of a list item whose first line is a bare `-`.
  Others are a paragraph of a list item indented four spaces after one indented
  less, an HTML comment opened in a paragraph and never closed, text after an
  empty comment `<!-->` in a paragraph up to the next `-->` in the file, inline
  code delimited by backtick runs of different lengths, an escaped backtick
  inside inline code, a fence on a paragraph's continuation line, and a fence
  left open inside a list item.
- Rare spellings of a GitHub URL, such as one with `:443` after the host.
  Others are `./` between the owner and the repository name, an autolink
  starting with `www.`, and a `/` written with a backslash escape or as a
  character reference, numeric or named (`&sol;`).
- Rare forms of syntax, such as an `href=` whose value is on the next line.
  Others are a reference label over two lines, an escaped `]` in a label, and
  the `src` of an `img`.

It also reads a link inside an HTML block, inside a fence or indented code in
a block quote, inside indented code in a list item, or inside inline code that
spans lines as if it were text, cuts a target at its first `)`, leaves
percent-encoded bytes outside ASCII encoded, and reports an anchor of a
Setext heading, a title underlined with `=` or `-`, as a heading the file
lacks. A URL that reaches this repository
under another name, such as a fork, a `raw.githubusercontent.com` address or a
shortened link, is not recognized: which names lead here cannot be read from
the tree. The check does not judge whether the documents are right, or whether
a commit marked `Behavior: unchanged` really is; review does. To run the same
check on each commit in your clone, install the commit-msg hook once:

```sh
sh scripts/install-hooks.sh
```

The hook sees only the staged change, so on `git commit --amend` it checks just
what the amendment adds; CI checks the whole commit. On a branch that does not
have `scripts/check-docs.sh` yet, the hook says so and lets the commit through. On a push to `main`, CI
checks the commits the push added. When the previous tip is unknown, as after a
force-push or on a manual run, it checks only the tree at the head.

## Documentation

The roles of the documents under `docs/` are listed in
[docs/README.md](docs/README.md).

- Write primary documentation in English. Keep existing Japanese translations in sync when changing the corresponding English documents.
- A document without translations, such as `docs/README.md`, links a translated document by its English version only. A translation links the versions in its own language.
- Each language version starts with one language line naming every version, the current one unlinked (`English | [日本語](design.jp.md)`). Adding a language changes only those lines. Links to other documents go on a separate line.
- Keep detailed decisions in the design document. The differences list contains summaries and links, not duplicated explanations of rationale, scope, implementation, or open questions.
- A decision in the design states the forces it weighs and the alternatives it refuses, each with the reason that still holds, so a later reader can tell whether that reason has expired before keeping or reversing the decision. When a reason stops holding, rewrite the decision.
- When the design defines a behavior the standards or the OpenSSH documentation leave open, add or update its `U-xx` row in both language versions of [definitions.md](docs/definitions.md), citing the source section.
- When a difference is accepted, update the design document and add or update its comparison row in both language versions of the differences list. Preserve its ID and link to the detailed decision.
- If a decision originated in the review, state it in the design; the review keeps the finding as it stood that day and points at the design section with a relative link. Keep unaccepted proposals distinct from accepted requirements.
- Describe upstream differences neutrally; do not label them as defects or bug fixes without an explicit decision to do so. Each difference states the apparent upstream intent and the reason to differ, taken from the design stance list.
- Distinguish accepted designs from implemented and verified behavior. Record verification narratives as the [recording policy](docs/validation.md#recording-policy) says; the design document names the validation matrix rows it depends on.
- The design and the differences list are living documents: when a decision changes, edit the section so it states the current design. Do not add decision dates, "superseded" notes, or former behavior; the history is in git.
- What is not decided goes in [open-questions.md](docs/open-questions.md), not in the design. When an item is decided, remove it there and state the result in the design.
- Living documents do not link to dated records such as validation result sections or the review; records may link to living documents. Only the documents index, the validation matrix, the changelog and the records themselves link into the records.
- When moving or renaming a document or a heading, update the links to it; the documentation check refuses a relative link whose file or heading is gone.

## Changelog

A user-visible change adds an entry under `[Unreleased]` in
[CHANGELOG.md](CHANGELOG.md), in the Keep a Changelog sections (Added, Changed,
Deprecated, Removed, Fixed, Security). A release renames `[Unreleased]` to the
version and date.

## Releases

Releases are signed tags `vX.Y.Z` on `main`, starting at v0.0.1. Pushing a tag
runs [release.yml](.github/workflows/release.yml): it checks the tag, runs the
tests on Linux, Windows, and macOS and against the Linux fixture, builds the
Windows archive, creates the GitHub release, and publishes to crates.io. A tag
containing `-`, such as `v0.0.1-pre`, is a prerelease: it runs the same
pipeline at the version `main` already carries and never publishes to crates.io.

### Rehearse with a prerelease

1. Update `main`:

   ```sh
   git switch main
   git pull --ff-only
   ```

2. Tag, check the signature, and push:

   ```sh
   git tag -s vX.Y.Z-pre -m "Prerelease vX.Y.Z-pre"
   git tag -v vX.Y.Z-pre
   git push origin vX.Y.Z-pre
   ```

   `git tag -v` must print a good signature.

3. Watch the run with `gh run watch` until every job but "Publish to crates.io"
   succeeds; that one is skipped.
4. Check the release page: it is marked as a prerelease and carries
   `ssh-copy-id-x86_64-pc-windows-msvc.zip`. Download it, unpack it, and run
   `ssh-copy-id.exe -h`, which prints the usage and exits 1.

### Cut the release

1. Update `main` as above.
2. In `Cargo.toml`, set `version` to `X.Y.Z`, then run `cargo check` to update
   `Cargo.lock`.
3. In `CHANGELOG.md`, rename `[Unreleased]` to `[X.Y.Z] - YYYY-MM-DD` and add an
   empty `[Unreleased]` above it.
4. Commit and push the bump, which reaches `main` without a pull request:

   ```sh
   git add Cargo.toml Cargo.lock CHANGELOG.md
   git commit -S -m "Release vX.Y.Z"
   git push origin main
   ```

5. Wait for CI on `main` to pass.
6. Tag, check the signature, and push:

   ```sh
   git tag -s vX.Y.Z -m "Release vX.Y.Z"
   git tag -v vX.Y.Z
   git push origin vX.Y.Z
   ```

7. Watch the run. "Publish to crates.io" waits in the `release` environment
   until the owner approves it on the run page; approve it after the GitHub
   release looks right.
8. Check the release page and `https://crates.io/crates/ssh-copy-id`.
9. Publish the winget manifest for `ShortArrow.ssh-copy-id`. It is written by
   hand, and a manifest copied from the previous version keeps that version's
   `LicenseUrl`: set it to a file of the new tag that exists, such as
   `https://github.com/ShortArrow/ssh-copy-id/blob/vX.Y.Z/LICENSE-MIT`, not to
   `LICENSE`, which the repository no longer has. Set `PrivacyUrl` to
   `https://github.com/ShortArrow/ssh-copy-id/blob/vX.Y.Z/docs/privacy-policy.md`, the
   page at the new tag.

Publishing uses crates.io trusted publishing: the crate's settings on crates.io
name the repository `ShortArrow/ssh-copy-id` and the workflow `release.yml`, so
no token is stored. The setting also names the environment `release`, so only an
approved run can publish. crates.io accepts a Trusted Publisher only for a crate that already exists, so version 0.0.0 was published once on 2026-10-03 from the owner's account (shown as the publisher on crates.io), not through Trusted Publisher; it has no tag or GitHub release. A rerun after a partial failure skips the publish when the
version is already on crates.io.
