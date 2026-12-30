#!/bin/sh
# Examples for needs-build.sh: each gives the paths a change touches, one a
# line, and the answer expected.
set -u

here=$(cd "$(dirname "$0")" && pwd)
script="$here/needs-build.sh"
pass=0
fail=0

expect() {
  name=$1
  want=$2
  got=$(printf '%s' "$3" | sh "$script")
  if [ "$got" = "$want" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL: %s (answered %s, expected %s)\n' "$name" "$got" "$want"
  fi
}

document() {
  expect "$1 alone needs no build" false "$1
"
}

code() {
  expect "$1 needs the builds: $2" true "$1
"
}

document README.md
document CHANGELOG.md
document CONTRIBUTING.md
document .github/SECURITY.md
document docs/design.md
document docs/design.jp.md
document docs/behaviors.md
document docs/records/prior-art.md

expect "documents together need no build" false 'README.md
CHANGELOG.md
docs/design.md
docs/records/design-review.md
'
expect "one source file among documents needs the builds" true 'README.md
src/app.rs
docs/design.md
'
expect "one workflow among documents needs the builds" true 'CHANGELOG.md
.github/workflows/ci.yml
'

# An answer that cannot be worked out runs everything.
expect "a change that names no path needs the builds" true ''
expect "an empty line alone needs the builds" true '
'
expect "a last path without its line end is still read" true 'README.md
src/main.rs'

code src/app.rs "a source file"
code Cargo.toml "the package description"
code Cargo.lock "the locked dependencies"
code scripts/check-docs.sh "a script the documents job runs"
code scripts/notes.md "Markdown beside the scripts the jobs run"
code .github/workflows/ci.yml "the workflow itself"
code tests/environments/windows/README.md "Markdown a fixture could carry"
code tests/upstream/README.md "Markdown beside the pinned upstream script"
code docs/images/shot.png "a file that is not Markdown"
code docs/build.rs "a program kept in docs/"
code docs/notes.md.rs "a name that only holds .md"
code docs/records/deep/x.md "a directory of docs/records/ nothing vouches for"
code docs.md "a file only named like the docs directory"
code sub/README.md "a README that is not the root one"
code LICENSE-MIT "a file the package carries"

# The raw listing carries the file modes. A document path whose content is not
# a regular file, or that becomes executable, needs the builds.
tab=$(printf '\t')
raw() {
  name=$1
  want=$2
  old=$3
  new=$4
  status=$5
  path=$6
  expect "$name" "$want" ":$old $new 1111111 2222222 $status$tab$path
"
}
raw "a document changed in place" false 100644 100644 M docs/design.md
raw "a document added" false 000000 100644 A docs/new.md
raw "a document deleted" false 100644 000000 D README.md
raw "a document that becomes a symbolic link" true 100644 120000 T docs/design.md
raw "a symbolic link added as a document" true 000000 120000 A docs/link.md
raw "a symbolic link document deleted" true 120000 000000 D docs/link.md
raw "a document that becomes a submodule" true 100644 160000 T docs/sub.md
raw "a document that becomes executable" true 100644 100755 M README.md
raw "an executable document added" true 000000 100755 A CHANGELOG.md
raw "a source file changed in place" true 100644 100644 M src/app.rs
expect "a raw line with a quoted path needs the builds" true ":100644 100644 1111111 2222222 M${tab}\"docs/\\343.md\"
"

# A file moved from the source into docs/: both of its paths must be listed.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git -C "$work" init -q
mkdir "$work/src" "$work/docs"
printf 'fn main() {}\n' > "$work/src/main.rs"
git -C "$work" add -A
before=$(git -C "$work" write-tree)
git -C "$work" mv src/main.rs docs/main.md
after=$(git -C "$work" write-tree)
expect "a source file moved among the documents needs the builds" true \
  "$(git -C "$work" diff --no-renames --raw "$before" "$after")
"

# The workflow must list paths the same way, or the example above pins only
# this script.
if grep -q -- 'git diff --no-renames --raw' "$here/../.github/workflows/ci.yml"; then
  pass=$((pass + 1))
else
  fail=$((fail + 1))
  echo "FAIL: the workflow does not list paths with --no-renames"
fi

# Only an explicit `false` skips: three jobs skip as a whole and the test
# matrix skips its three steps, so a scope job that fails or answers nothing
# runs everything. Only a pull request has a base to read.
gated=$(grep -c "needs.scope.outputs.build != 'false'" "$here/../.github/workflows/ci.yml")
if [ "$gated" -eq 6 ]; then
  pass=$((pass + 1))
else
  fail=$((fail + 1))
  echo "FAIL: $gated places skip only on an explicit false, expected 6"
fi
# Without `!cancelled()` a failing scope job would skip the jobs that wait for it.
cancelled=$(grep -c "if: \${{ !cancelled() && needs.scope.outputs.build != 'false' }}" "$here/../.github/workflows/ci.yml")
whole=$(grep -c 'if: \${{ !cancelled() }}$' "$here/../.github/workflows/ci.yml")
if [ "$cancelled" -eq 3 ] && [ "$whole" -eq 1 ]; then
  pass=$((pass + 1))
else
  fail=$((fail + 1))
  echo "FAIL: $cancelled jobs skip on a false answer and keep running after a failed scope job, expected 3; $whole test job, expected 1"
fi
if grep -q 'BASE: ${{ github.event.pull_request.base.sha }}$' "$here/../.github/workflows/ci.yml"; then
  pass=$((pass + 1))
else
  fail=$((fail + 1))
  echo "FAIL: the scope job reads a base other than the pull request's"
fi

printf 'needs-build: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
