#!/bin/sh
# Tests for check-behaviors.sh: each case breaks one thing in a throwaway tree
# and expects the check to pass or to fail naming it.
set -u

here=$(cd "$(dirname "$0")" && pwd)
script="$here/check-behaviors.sh"
pass=0
fail=0
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# A tree whose table has rows A-01, A-02 and I-01, each pinned and all correct.
new_tree() {
  tree="$work/$1"
  mkdir -p "$tree/docs" "$tree/src" "$tree/tests"
  printf '#[cfg(test)]\nmod tests {\n    #[test]\n    fn a01_runs() {}\n\n    #[test]\n    #[cfg(unix)]\n    fn a02_unix_only() {}\n\n    fn helper() {}\n}\n' > "$tree/src/app.rs"
  printf '#[test]\nfn i1_installs() {}\n' > "$tree/tests/unix.rs"
  {
    printf '| ID | Given | When | Then | Pinned by | Differs |\n| --- | --- | --- | --- | --- | --- |\n'
    printf '| A-01 | g | w | t | `src/app.rs::a01_runs` | no |\n'
    printf '| A-02 | g | w | t | `src/app.rs::a02_unix_only`<br>`tests/unix.rs::i1_installs` | no |\n'
    printf '| I-01 | g | w | t | none | unknown |\n'
    printf '\nRows: A 2, I 1\n'
  } > "$tree/docs/behaviors.md"
}

# Replaces the text $2 by $3 in the table of tree $1.
edit_table() {
  sed "s#$2#$3#" "$work/$1/docs/behaviors.md" > "$work/x" && mv "$work/x" "$work/$1/docs/behaviors.md"
}

expect() { # <pass|fail> <label> <tree> [text the failure must print]
  if sh "$script" "$work/$3" >"$work/out" 2>&1; then got=pass; else got=fail; fi
  if [ "$got" = "$1" ] && { [ -z "${4:-}" ] || grep -q "$4" "$work/out"; }; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    echo "FAIL: $2 (wanted $1, got $got)"
    cat "$work/out"
  fi
}

new_tree ok
expect pass "every cited test exists and the rows hold together" ok

new_tree renamed
sed 's/fn a01_runs/fn a01_runs_renamed/' "$work/renamed/src/app.rs" > "$work/x" && mv "$work/x" "$work/renamed/src/app.rs"
expect fail "a renamed test is named" renamed "no #\[test\] function a01_runs"

new_tree removed
printf '#[test]\nfn other() {}\n' > "$work/removed/tests/unix.rs"
expect fail "a removed test is named" removed "no #\[test\] function i1_installs"

new_tree moved
rm "$work/moved/tests/unix.rs"
expect fail "a deleted file is named" moved "tests/unix.rs does not exist"

new_tree unmarked
sed '3d' "$work/unmarked/src/app.rs" > "$work/x" && mv "$work/x" "$work/unmarked/src/app.rs"
expect fail "a function that is no longer a test is named" unmarked "no #\[test\] function a01_runs"

new_tree nothing
printf '| A-01 | g | w | t | none | unknown |\n\nRows: A 1\n' > "$work/nothing/docs/behaviors.md"
expect pass "a table that pins nothing is allowed when it says so" nothing
printf 'no table here\n' > "$work/nothing/docs/behaviors.md"
expect fail "a document without a row fails" nothing "has no row"

# 1. A citation the pattern does not know is not skipped.
new_tree hyphen
edit_table hyphen 'src/app.rs::a01_runs' 'src/app-x.rs::a01_runs'
expect fail "a hyphen in the path is named" hyphen "A-01 cites .*app-x.rs"
new_tree norsext
edit_table norsext 'src/app.rs::a01_runs' 'src/app::a01_runs'
expect fail "a missing .rs is named" norsext "A-01 cites"
new_tree dotname
edit_table dotname 'src/app.rs::a01_runs' 'src/app.rs::a01.runs'
expect fail "a dot in the name is named" dotname "A-01 cites"
new_tree outside
edit_table outside 'src/app.rs::a01_runs' 'docs/app.rs::a01_runs'
expect fail "a path outside src and tests is named" outside "A-01 cites"
new_tree bare
edit_table bare '`src/app.rs::a01_runs`' 'a01_runs'
expect fail "a bare name is named" bare "A-01 cites"
new_tree emptycell
edit_table emptycell '`src/app.rs::a01_runs`' ''
expect fail "an empty Pinned by cell is named" emptycell "A-01 has an empty Pinned by"

# 2. A removed row does not pass unnoticed.
new_tree gap
grep -v '^| A-01 ' "$work/gap/docs/behaviors.md" > "$work/x" && mv "$work/x" "$work/gap/docs/behaviors.md"
expect fail "a removed first row is named" gap "A-02 follows no A row"
new_tree middle
printf '| A-03 | g | w | t | none | unknown |\n' >> "$work/middle/docs/behaviors.md"
sed 's/Rows: A 2, I 1/Rows: A 3, I 1/' "$work/middle/docs/behaviors.md" > "$work/x" && mv "$work/x" "$work/middle/docs/behaviors.md"
grep -v '^| A-02 ' "$work/middle/docs/behaviors.md" > "$work/x" && mv "$work/x" "$work/middle/docs/behaviors.md"
expect fail "a removed middle row is named" middle "A-03 follows A-01"
new_tree last
grep -v '^| I-01 ' "$work/last/docs/behaviors.md" > "$work/x" && mv "$work/x" "$work/last/docs/behaviors.md"
expect fail "a removed last row is named by the stated count" last "states 'Rows: A 2, I 1'"
new_tree repeat
printf '| A-02 | g | w | t | none | unknown |\n' >> "$work/repeat/docs/behaviors.md"
expect fail "a repeated id is named" repeat "A-02 follows A-02"
new_tree nocount
grep -v '^Rows: ' "$work/nocount/docs/behaviors.md" > "$work/x" && mv "$work/x" "$work/nocount/docs/behaviors.md"
expect fail "a missing Rows line is named" nocount "no line 'Rows:"
new_tree cells
edit_table cells '| A-01 | g | w | t |' '| A-01 | g | w | a \| b | t |'
expect fail "a row with the wrong number of cells is named" cells "A-01 has"

# 3. Differs agrees with Pinned by.
new_tree oldmark
edit_table oldmark '`src/app.rs::a01_runs` | no |' '`src/app.rs::a01_runs` | no (read) |'
expect fail "a Differs form the legend does not define is named" oldmark "A-01 has Differs no (read)"
new_tree nopin
edit_table nopin '| none | unknown |' '| none | no |'
expect fail "Differs no without a pinning test is named" nopin "I-01 says Differs no but nothing pins it"
new_tree pinned
edit_table pinned '`src/app.rs::a01_runs` | no |' '`src/app.rs::a01_runs` | unknown |'
expect fail "Differs unknown with a cited test is named" pinned "A-01 says Differs unknown but cites a test"

echo "check-behaviors.test: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
