#!/bin/sh
# Tests for check-docs.sh: each case builds a throwaway repository, stages a
# change, and expects the commit-msg check, or the range check, to pass or fail.
set -u

here=$(cd "$(dirname "$0")" && pwd)
script="$here/check-docs.sh"
pass=0
fail=0
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# A repository holding the documents the check reads and one commit.
new_repo() {
  repo="$work/$1"
  git init -q "$repo"
  cd "$repo" || exit 1
  git config user.email test@example.invalid
  git config user.name test
  git config commit.gpgsign false
  git config core.autocrlf false
  mkdir -p src docs scripts
  printf 'fn main() {}\n' > src/main.rs
  printf '| ID |\n| D-01 | x |\n' > docs/compatibility.md
  printf '| ID |\n| D-01 | x |\n' > docs/compatibility.jp.md
  printf '| U-01 | x |\n' > docs/definitions.md
  printf '| U-01 | x |\n' > docs/definitions.jp.md
  printf 'design\n' > docs/design.md
  printf 'design\n' > docs/design.jp.md
  printf 'record\n' > docs/validation.md
  printf '# Changelog\n\n## [Unreleased]\n\n## [0.1.0] - 2026-01-01\n\n- old\n' > CHANGELOG.md
  cp "$script" scripts/check-docs.sh
  git add -A
  git commit -q -m "Start"
}

# Runs the commit-msg check on the staged change with message $2 and expects $1.
expect_commit() { # <pass|fail> <message> <label> [text the failure must print]
  printf '%s\n' "$2" > "$work/msg"
  if sh "$script" commit-msg "$work/msg" >"$work/out" 2>&1; then got=pass; else got=fail; fi
  verdict "$1" "$got" "$3" "${4:-}"
}

verdict() { # <want> <got> <label> [text the failure must print]
  if [ "$1" = "$2" ] && { [ -z "${4:-}" ] || grep -q -F -- "$4" "$work/out"; }; then
    pass=$((pass + 1))
    printf '  ok   %s\n' "$3"
  else
    fail=$((fail + 1))
    printf '  FAIL want=%s got=%s  %s\n' "$1" "$2" "$3"
    sed 's/^/       /' "$work/out"
  fi
}

changed_src() { printf 'fn main() { let _ = 1; }\n' > src/main.rs; git add src/main.rs; }
unreleased_entry() {
  printf '# Changelog\n\n## [Unreleased]\n\n- new\n\n## [0.1.0] - 2026-01-01\n\n- old\n' > CHANGELOG.md
  git add CHANGELOG.md
}
design_both() { printf 'more\n' >> docs/design.md; printf 'more\n' >> docs/design.jp.md; git add docs; }

echo "commit-msg"

new_repo c01; changed_src
expect_commit fail "Change main" "a src change without a Behavior trailer fails" "without a 'Behavior: changed'"

new_repo c02; changed_src
expect_commit pass "Move main

Behavior: unchanged" "a src change declared unchanged passes"

new_repo c03; changed_src; design_both
expect_commit fail "Change main

Behavior: changed" "a behavior change without a changelog entry fails" "adds no line under"

new_repo c04; changed_src; unreleased_entry
expect_commit fail "Change main

Behavior: changed" "a behavior change without a docs change fails" "changes no document under docs/"

new_repo c05; changed_src; unreleased_entry; design_both
expect_commit pass "Change main

Behavior: changed" "a behavior change with changelog and both docs passes"

new_repo c06; changed_src; design_both
printf '# Changelog\n\n## [Unreleased]\n\n## [0.1.0] - 2026-01-01\n\n- old\n- late\n' > CHANGELOG.md; git add CHANGELOG.md
expect_commit fail "Change main

Behavior: changed" "a changelog entry under a released version fails" "adds no line under"

new_repo c07; printf 'more\n' >> docs/design.md; git add docs
expect_commit fail "Edit the design" "an English document changed without its translation fails" "but not its counterpart docs/design.jp.md"

new_repo c08; printf 'more\n' >> docs/design.jp.md; git add docs
expect_commit fail "Edit the design" "a translation changed without its English document fails" "but not its counterpart docs/design.md"

new_repo c09; printf 'more\n' >> docs/validation.md; git add docs
expect_commit pass "Record a run" "a document without a translation changes alone"

new_repo c10; changed_src; unreleased_entry; design_both
printf '| D-02 | y |\n' >> docs/compatibility.md; git add docs
printf '// D-02\n' >> src/main.rs; git add src
expect_commit fail "Change main (D-02)

Behavior: changed" "a named difference missing from the Japanese list fails" "names D-02, which has no row in docs/compatibility.jp.md"

new_repo c11; changed_src; unreleased_entry; design_both
printf '| D-02 | y |\n' >> docs/compatibility.md
printf '| D-02 | y |\n' >> docs/compatibility.jp.md; git add docs
printf '// D-02\n' >> src/main.rs; git add src
expect_commit pass "Change main (D-02)

Behavior: changed" "a named difference added to both lists passes"

new_repo c15; printf 'more\n' >> docs/design.md; printf 'more\n' >> docs/design.jp.md; git add docs
expect_commit pass "Reword the design of D-01" "a message naming an existing difference without changing its row passes"

new_repo c16; printf 'more\n' >> docs/design.md; printf 'more\n' >> docs/design.jp.md; git add docs
expect_commit fail "Describe D-03" "a message naming a difference without a row fails" "names D-03, which has no row in docs/compatibility.md"

new_repo c12;printf '// see D-09\n' >> src/main.rs; git add src
expect_commit fail "Mention a difference

Behavior: unchanged" "a reference to a difference without a row fails" "D-09 is mentioned but has no row in docs/compatibility.md"

new_repo c13; printf '// see U-02\n' >> src/main.rs; git add src
expect_commit fail "Mention a definition

Behavior: unchanged" "a reference to a definition without a row fails" "U-02 is mentioned but has no row in docs/definitions.md"

new_repo c14; changed_src
expect_commit pass "Move main

Behavior: unchanged
# Please enter the commit message for your changes." "comment lines of the editor are ignored"

new_repo c17; changed_src; design_both
printf '# Changelog\n\n1\n2\n3\n4\n5\n\n## [Unreleased]\n\n- new\n\n## [0.1.0] - 2026-01-01\n\n- old\n' > CHANGELOG.md; git add CHANGELOG.md
expect_commit pass "Change main

Behavior: changed" "a one-line entry below line 9 of the changelog passes"

new_repo c18; printf '# Changelog\r\n\r\n## [Unreleased]\r\n\r\n## [0.1.0] - 2026-01-01\r\n\r\n- old\r\n' > CHANGELOG.md
git add CHANGELOG.md; git commit -q -m "Use CRLF"
changed_src; design_both
printf '# Changelog\r\n\r\n## [Unreleased]\r\n\r\n\r\n\r\n## [0.1.0] - 2026-01-01\r\n\r\n- old\r\n' > CHANGELOG.md; git add CHANGELOG.md
expect_commit fail "Change main

Behavior: changed" "blank CRLF lines in a CRLF changelog are no entry" "adds no line under"

new_repo c19; changed_src
expect_commit fail "Change main

Behavior: changed
Behavior: unchanged" "a message declaring both behaviors fails" "both 'Behavior: changed' and 'Behavior: unchanged'"

new_repo c20; printf 'See [the plan](docs/plan.md).\n' > guide.md; git add guide.md
expect_commit fail "Add a guide" "a link to a file not in the tree fails" "guide.md:1 links to docs/plan.md, which is not in the tree"

new_repo c21; printf '# Design\n\n## Key Input\n' > docs/design.md; cp docs/design.md docs/design.jp.md
printf 'See [input](docs/design.md#key-output).\n' > guide.md; git add -A
expect_commit fail "Add a guide" "a link to a heading the file lacks fails" "guide.md:1 links to docs/design.md#key-output, which has no such heading"

new_repo c22
printf '# Design\n\n## Exit Statuses, Messages, and `-n`\n\n## Notes\n\n## Notes\n\n## 終了コード・メッセージ・特殊な接続先\n' > docs/design.md
cp docs/design.md docs/design.jp.md
printf '%s\n' '# Guide' '' '[a](docs/design.md#exit-statuses-messages-and--n) [b](docs/design.md#notes-1)' \
  '[c](docs/design.md#終了コードメッセージ特殊な接続先) [d](#guide) [e](docs/) [f](./docs/../guide.md)' > guide.md
git add -A
expect_commit pass "Add a guide" "links to existing files, directories and headings pass"

new_repo c23
printf '%s\n' '# Guide' '' '`[a](nope.md)` and' '```' '[b](nope.md)' '```' '[c](https://example.invalid/nope.md) [d](mailto:a@example.invalid)' > guide.md
git add guide.md
expect_commit pass "Add a guide" "links in code and links to other sites are not checked"

new_repo c24; printf 'See [the guide](guide.md#nowhere).\r\n' > notes.md; printf '# Guide\r\n' > guide.md; git add -A
expect_commit fail "Add notes" "an anchor is checked in a CRLF file too" "notes.md:1 links to guide.md#nowhere, which has no such heading"

new_repo c25; printf '# メモ\n' > docs/設計メモ.md
printf 'See [the memo](docs/設計メモ.md#メモ).\n' > guide.md; git add -A
expect_commit pass "Add a guide" "a link to a file with a Japanese name passes"

new_repo c26; mkdir -p docs/records; printf '# Run
' > docs/records/run.md
printf 'See [the run](docs/records/run.md).
' > guide.md; git add -A
expect_commit fail "Add a guide" "a living document linking into the records fails" "guide.md:1 links to docs/records/run.md, a record; only docs/README.md, docs/validation.md, CHANGELOG.md and the records themselves link into docs/records/"

new_repo c27; mkdir -p docs/records; printf '# Run
' > docs/records/run.md
printf 'See [the run](records/run.md#run).
' | tee docs/README.md >> docs/validation.md
printf 'See [the run](docs/records/run.md).
' >> CHANGELOG.md
printf 'See [the run](run.md).
' > docs/records/other.md; git add -A
expect_commit pass "Add records" "the index, the matrix, the changelog and other records may link into the records"

# A guide whose line $2 links into the records written as $1; expects $3.
records_link() { # <label> <line> <pass|fail>
  new_repo "$4"; mkdir -p docs/records; printf '# Run\n' > docs/records/run.md
  printf '%s\n' "$2" > guide.md; git add -A
  if [ "$3" = fail ]; then
    expect_commit fail "Add a guide" "$1" "guide.md:1 links to"
  else
    expect_commit pass "Add a guide" "$1"
  fi
}
records_link "a reference definition into the records fails" '[run]: docs/records/run.md' fail c28
records_link "an HTML link into the records fails" '<a href="docs/records/run.md">run</a>' fail c29
records_link "an autolink to the records on GitHub fails" '<https://github.com/ShortArrow/ssh-copy-id/blob/main/docs/records/run.md>' fail c30
records_link "an inline link to the records on GitHub fails" '[run](https://github.com/ShortArrow/ssh-copy-id/tree/main/docs/records)' fail c31
records_link "a link to the records directory with a slash fails" '[runs](docs/records/)' fail c32
records_link "a link to the records directory fails" '[runs](docs/records)' fail c33
records_link "a link into the records with a title fails" '[run](docs/records/run.md "the run")' fail c34

new_repo c35; printf 'See [the plan](plan.md "a plan").\n' > guide.md; git add guide.md
expect_commit fail "Add a guide" "a link with a title to a file not in the tree fails" "guide.md:1 links to plan.md, which is not in the tree"

new_repo c36; printf '%s\n' '# Guide' '' 'Write it so:' '' '    [x](nope.md)' '' 'Done.' > guide.md; git add guide.md
expect_commit pass "Add a guide" "a link in an indented code block is not checked"

new_repo c37; printf '%s\n' '# Guide' '' '- An item' '' '    with [x](nope.md) in its second paragraph' > guide.md; git add guide.md
expect_commit fail "Add a guide" "a link in an indented list paragraph is still checked" "guide.md:5 links to nope.md, which is not in the tree"

# A guide made of the lines after $4, beside a record and a file with a space
# in its name; expects $2, and on failure the text $3.
guide_case() { # <case> <pass|fail> <label> <text the failure must print> <line>...
  new_repo "$1"; want=$2; label=$3; text=$4; shift 4
  mkdir -p docs/records; printf '# Run\n' > docs/records/run.md; printf '# Plan\n' > 'plan b.md'
  printf '%s\n' "$@" > guide.md; git add -A
  expect_commit "$want" "Add a guide" "$label" "$text"
}
rec='a record; only'
guide_case c38 fail "an inline link whose target is on the next line fails" "guide.md:2 links to" 'See [run](' 'docs/records/run.md).'
guide_case c39 fail "an inline link with spaces around its target fails" "$rec" '[run]( docs/records/run.md )'
guide_case c40 fail "a reference definition whose target is on the next line fails" "guide.md:2 links to" '[run]:' '  docs/records/run.md'
guide_case c41 fail "a reference definition in a block quote fails" "$rec" '> [run]: docs/records/run.md'
guide_case c42 fail "a reference definition in a list item fails" "$rec" '- [run]: docs/records/run.md'
guide_case c43 fail "an unquoted href into the records fails" "$rec" '<a href=docs/records/run.md>run</a>'
guide_case c44 fail "a GitHub URL with an encoded letter fails" "$rec" '<https://github.com/ShortArrow/ssh-copy-id/blob/main/docs/%72ecords/run.md>'
guide_case c45 fail "a GitHub URL with a dot segment fails" "$rec" '<https://github.com/ShortArrow/ssh-copy-id/blob/main/./docs/records/run.md>'
guide_case c46 fail "a GitHub URL on a branch whose name holds a slash fails" "$rec" '<https://github.com/ShortArrow/ssh-copy-id/blob/docs/records-links/docs/records/run.md>'
guide_case c47 fail "a relative link with an encoded letter fails" "$rec" '[run](docs/%72ecords/run.md)'
guide_case c48 fail "a line of backticks with a backtick after it opens no fence" "$rec" '```not`a fence' '[run](docs/records/run.md)'
guide_case c49 pass "tildes do not close a fence of backticks" "" '```' '~~~' '[x](nope.md)' '```'
guide_case c50 pass "three backticks do not close a fence of four" "" '````' '```' '[x](nope.md)' '````'
guide_case c51 fail "a link between escaped backticks is read" "$rec" 'A \`[run](docs/records/run.md)\` here'
guide_case c52 pass "a target in angle brackets with a space passes" "" '[plan](<plan b.md>)'
guide_case c53 fail "a target in angle brackets is checked" "guide.md:1 links to nope b.md" '[plan](<nope b.md>)'
guide_case c54 pass "a link in an HTML comment is not checked" "" '<!-- [x](nope.md) -->' '<!--' '[y](nope.md)' '-->'
guide_case c55 fail "a link after an HTML comment on its line is checked" "guide.md:1 links to nope.md" '<!-- c --> [x](nope.md)'
guide_case c56 fail "a GitHub blame URL into the records fails" "$rec" '<https://github.com/ShortArrow/ssh-copy-id/blame/main/docs/records/run.md>'
guide_case c57 fail "a slash written as a character reference fails" "$rec" '[run](docs&#47;records/run.md)'
guide_case c58 fail "a slash written as a hexadecimal character reference fails" "$rec" '[run](docs&#x2F;records/run.md)'
guide_case c59 fail "a slash escaped with a backslash fails" "$rec" '[run](docs\/records/run.md)'

echo "range"

new_repo r01
git rm -q scripts/check-docs.sh; git commit -q -m "Drop the check"
changed_src; git commit -q -m "Change main without a trailer"
mkdir -p scripts; cp "$script" scripts/check-docs.sh; git add scripts; git commit -q -m "Bring the check back"
base=$(git rev-list --max-parents=0 HEAD)
if sh "$script" range "$base" HEAD >"$work/out" 2>&1; then got=pass; else got=fail; fi
verdict pass "$got" "a commit made before the check existed is not checked"

new_repo r02
base=$(git rev-parse HEAD)
changed_src; git commit -q -m "Change main without a trailer"
if sh "$script" range "$base" HEAD >"$work/out" 2>&1; then got=pass; else got=fail; fi
verdict fail "$got" "a commit after the check existed is checked" "Change main without a trailer: changes src/"

new_repo r03
base=$(git rev-parse HEAD)
changed_src; git commit -q -m "Move main" -m "Behavior: unchanged"
if sh "$script" range "$base" HEAD >"$work/out" 2>&1; then got=pass; else got=fail; fi
verdict pass "$got" "a declared commit in the range passes"

expect_range() { # <pass|fail> <base> <label> [text the failure must print]
  if sh "$script" range "$2" HEAD >"$work/out" 2>&1; then got=pass; else got=fail; fi
  verdict "$1" "$got" "$3" "${4:-}"
}

new_repo r04
base=$(git rev-parse HEAD)
printf '// see D-09\n' >> src/main.rs; git add src; git commit -q -m "Mention a difference" -m "Behavior: unchanged"
expect_range fail "$base" "a reference without a row at the head fails" "D-09 is mentioned but has no row in docs/compatibility.md"

new_repo r05
base=$(git rev-parse HEAD)
changed_src; git commit -q -m "Change main" -m "Behavior: changed"
expect_range fail "$base" "a behavior change without changelog and docs fails" "adds no line under"

new_repo r06
base=$(git rev-parse HEAD)
printf '| D-02 | y |\n' >> docs/compatibility.md
printf 'more\n' >> docs/compatibility.jp.md; git add docs
git commit -q -m "Add D-02"
expect_range fail "$base" "a named difference missing from the Japanese list fails" "names D-02, which has no row in docs/compatibility.jp.md"

new_repo r07
expect_range fail no-such-commit "a base that names no commit fails" "cannot list the commits in no-such-commit..HEAD"

new_repo r08
base=$(git rev-parse HEAD)
printf 'See [the plan](plan.md).\n' > guide.md; git add guide.md; git commit -q -m "Add a guide"
expect_range fail "$base" "a broken link at the head fails" "guide.md:1 links to plan.md, which is not in the tree"

new_repo r09; base=$(git rev-parse HEAD); mkdir -p docs/records; printf '# Run
' > docs/records/run.md
printf 'See [the run](docs/records/run.md).
' > guide.md; git add -A; git commit -q -m "Add a guide"
expect_range fail "$base" "a living document linking into the records at the head fails" "guide.md:1 links to docs/records/run.md, a record"

echo "hook"

# Runs the hook install-hooks.sh installs on message $2 and expects $1.
expect_hook() { # <pass|fail> <message> <label> [text the output must print]
  printf '%s\n' "$2" > "$work/msg"
  if sh .git/hooks/commit-msg "$work/msg" >"$work/out" 2>&1; then got=pass; else got=fail; fi
  verdict "$1" "$got" "$3" "${4:-}"
}
install_hook() { sh "$here/install-hooks.sh" >/dev/null 2>&1; }

new_repo h01; install_hook; changed_src
expect_hook fail "Change main" "the hook refuses what the check refuses" "Behavior:"

new_repo h02; git rm -q scripts/check-docs.sh; git commit -q -m "Drop the check"; install_hook; changed_src
expect_hook pass "Change main" "on a branch without the check the hook says so and passes" "scripts/check-docs.sh is not on this branch"

new_repo h03; install_hook; rm scripts/check-docs.sh; mkdir scripts/check-docs.sh; changed_src
expect_hook fail "Change main" "a check that is there but cannot run still refuses" "cannot be read as a file"

new_repo h04; mkdir -p .git/hooks
printf '#!/bin/sh\n# Installed by scripts/install-hooks.sh.\nexit 0\n' > .git/hooks/commit-msg
install_hook; changed_src
expect_hook fail "Change main" "reinstalling replaces an earlier version of this hook" "Behavior:"

new_repo h05; mkdir -p .git/hooks; printf '#!/bin/sh\nexit 0\n' > .git/hooks/commit-msg
if sh "$here/install-hooks.sh" >"$work/out" 2>&1; then got=pass; else got=fail; fi
verdict fail "$got" "another commit-msg hook is left alone" "is not this hook"

printf '%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
