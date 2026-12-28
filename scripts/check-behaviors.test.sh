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

new_tree() {
  tree="$work/$1"
  mkdir -p "$tree/docs" "$tree/src" "$tree/tests"
  printf '#[cfg(test)]\nmod tests {\n    #[test]\n    fn a01_runs() {}\n\n    #[test]\n    #[cfg(unix)]\n    fn a02_unix_only() {}\n\n    fn helper() {}\n}\n' > "$tree/src/app.rs"
  printf '#[test]\nfn i1_installs() {}\n' > "$tree/tests/unix.rs"
  printf '| A-01 | x | `src/app.rs::a01_runs`<br>`src/app.rs::a02_unix_only` |\n| I-01 | y | `tests/unix.rs::i1_installs` |\n' > "$tree/docs/behaviors.md"
}

expect() { # <pass|fail> <label> <tree> [text the failure must print]
  if sh "$script" "$3" >"$work/out" 2>&1; then got=pass; else got=fail; fi
  if [ "$got" = "$1" ] && { [ -z "${4:-}" ] || grep -q "$4" "$work/out"; }; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    echo "FAIL: $2 (wanted $1, got $got)"
    cat "$work/out"
  fi
}

new_tree ok
expect pass "every cited test exists" "$work/ok"

new_tree renamed
sed 's/fn a01_runs/fn a01_runs_renamed/' "$work/renamed/src/app.rs" > "$work/x" && mv "$work/x" "$work/renamed/src/app.rs"
expect fail "a renamed test is named" "$work/renamed" "no #\[test\] function a01_runs"

new_tree removed
printf '#[test]\nfn other() {}\n' > "$work/removed/tests/unix.rs"
expect fail "a removed test is named" "$work/removed" "no #\[test\] function i1_installs"

new_tree moved
rm "$work/moved/tests/unix.rs"
expect fail "a deleted file is named" "$work/moved" "tests/unix.rs does not exist"

new_tree unmarked
sed 's/    #\[test\]\n    fn a01_runs/XX/; 3d' "$work/unmarked/src/app.rs" > "$work/x" && mv "$work/x" "$work/unmarked/src/app.rs"
expect fail "a function that is no longer a test is named" "$work/unmarked" "no #\[test\] function a01_runs"

new_tree empty
printf '| A-01 | x | none |\n' > "$work/empty/docs/behaviors.md"
expect fail "a table citing nothing fails" "$work/empty" "cites no test"

echo "check-behaviors.test: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
