#!/bin/sh
# Refuses a commit whose documentation does not keep up with it.
#
#   check-docs.sh commit-msg <message-file>   the staged change, from the commit-msg hook
#   check-docs.sh range <base> <head>         each commit in base..head, from CI
#
# For each commit:
# - A change under src/ carries a `Behavior: changed` or `Behavior: unchanged`
#   trailer, not both; whether behavior changed is the author's declaration.
# - `Behavior: changed` adds a line under `## [Unreleased]` in CHANGELOG.md
#   and changes at least one document under docs/.
# - Every D-xx or O-xx the message names has a row in both
#   docs/compatibility.md and docs/compatibility.jp.md after the commit.
# - A document under docs/ that has a translation, X.md beside X.jp.md,
#   changes together with it.
# Over the resulting tree, every D-xx and O-xx a living document or src/
# mentions has a row in both language versions of the differences list, and
# every U-xx one in both versions of the definitions.
#
# The range check skips merges and every commit made before this script
# existed in its parent. It does not judge whether the documents say the
# right thing, or whether a commit declared unchanged really is.
set -u

living='src docs/design.md docs/design.jp.md docs/compatibility.md docs/compatibility.jp.md docs/definitions.md docs/definitions.jp.md docs/open-questions.md README.md CONTRIBUTING.md'
self=scripts/check-docs.sh
failures=0
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

complain() {
  printf 'check-docs: %s\n' "$1" >&2
  failures=$((failures + 1))
}

# The message without comment lines, as git records it.
clean_message() { git stripspace --strip-comments < "$1"; }

# $1: label, $2: message file. Reads the changed paths from `changed_paths`,
# the zero-context diff of one path from `diff_of`, and a file from `show`.
check_change() {
  label=$1
  message=$2
  paths=$(changed_paths)
  declared=$(clean_message "$message" | git interpret-trailers --parse | sed -n 's/^Behavior: *//p')
  behavior=$(printf '%s\n' "$declared" | tail -n 1)
  if printf '%s\n' "$declared" | grep -q -x changed && printf '%s\n' "$declared" | grep -q -x unchanged; then
    complain "$label: declares both 'Behavior: changed' and 'Behavior: unchanged'"
    behavior=changed
  fi

  if printf '%s\n' "$paths" | grep -q '^src/'; then
    case $behavior in
      changed | unchanged) ;;
      *) complain "$label: changes src/ without a 'Behavior: changed' or 'Behavior: unchanged' trailer" ;;
    esac
  fi

  if [ "$behavior" = changed ]; then
    unreleased_entry_added || complain "$label: Behavior: changed adds no line under '## [Unreleased]' in CHANGELOG.md"
    printf '%s\n' "$paths" | grep -q '^docs/' || complain "$label: Behavior: changed changes no document under docs/"
  fi

  for id in $(clean_message "$message" | grep -o -w -E '[DO]-[0-9]{2}' | sort -u); do
    for list in docs/compatibility.md docs/compatibility.jp.md; do
      show "$list" | grep -q -E "^\| $id \|" ||
        complain "$label: names $id, which has no row in $list"
    done
  done

  for path in $(printf '%s\n' "$paths" | grep -E '^docs/.*\.md$'); do
    case $path in
      *.jp.md) other=${path%.jp.md}.md ;;
      *) other=${path%.md}.jp.md ;;
    esac
    if has_file "$other" && ! printf '%s\n' "$paths" | grep -q -x -- "$other"; then
      complain "$label: changes $path but not its counterpart $other"
    fi
  done
}

# Whether the diff of CHANGELOG.md adds a non-blank line inside the
# Unreleased section of the new file.
unreleased_entry_added() {
  range=$(show CHANGELOG.md | awk '
    /^## \[Unreleased\]/ { start = NR; next }
    start && !end && /^## \[/ { end = NR }
    END { if (start) print start, (end ? end : NR + 1) }')
  [ -n "$range" ] || return 1
  diff_of CHANGELOG.md | awk -v range="$range" '
    BEGIN { split(range, r, " ") }
    { sub(/\r$/, "") }
    /^@@/ { split($3, n, ","); line = substr(n[1], 2) + 0; next }
    /^\+\+\+/ { next }
    /^\+/ { if (line > r[1] && line < r[2] && $0 !~ /^\+[ \t]*$/) found = 1; line++; next }
    END { exit found ? 0 : 1 }'
}

# Every D-, O- and U- reference in the living documents has its rows.
check_references() {
  label=$1
  for id in $(mentioned_ids | sort -u); do
    case $id in
      U-*) lists='docs/definitions.md docs/definitions.jp.md' ;;
      *) lists='docs/compatibility.md docs/compatibility.jp.md' ;;
    esac
    for list in $lists; do
      show "$list" | grep -q -E "^\| $id \|" ||
        complain "$label: $id is mentioned but has no row in $list"
    done
  done
}


case ${1:-} in
  commit-msg)
    [ $# -eq 2 ] || { echo "usage: $0 commit-msg <message-file>" >&2; exit 2; }
    changed_paths() { git diff --cached --name-only; }
    diff_of() { git diff --cached -U0 -- "$1"; }
    show() { git show ":$1" 2>/dev/null; }
    has_file() { git cat-file -e ":$1" 2>/dev/null || git cat-file -e "HEAD:$1" 2>/dev/null; }
    mentioned_ids() { git grep --cached -w -o -h -E '[DOU]-[0-9]{2}' -- $living; }
    check_change "the staged change" "$2"
    check_references "the staged tree"
    ;;
  range)
    [ $# -eq 3 ] || { echo "usage: $0 range <base> <head>" >&2; exit 2; }
    message_file=$scratch/message
    commits=$(git rev-list --reverse --no-merges "$2..$3") ||
      { echo "check-docs: cannot list the commits in $2..$3" >&2; exit 2; }
    for commit in $commits; do
      git cat-file -e "$commit^:$self" 2>/dev/null || continue
      changed_paths() { git diff-tree --no-commit-id --name-only -r "$commit"; }
      diff_of() { git diff -U0 "$commit^" "$commit" -- "$1"; }
      show() { git show "$commit:$1" 2>/dev/null; }
      has_file() { git cat-file -e "$commit:$1" 2>/dev/null || git cat-file -e "$commit^:$1" 2>/dev/null; }
      git log -1 --format=%B "$commit" > "$message_file"
      check_change "$(git log -1 --format='%h %s' "$commit")" "$message_file"
    done
    head=$3
    show() { git show "$head:$1" 2>/dev/null; }
    mentioned_ids() { git grep -w -o -h -E '[DOU]-[0-9]{2}' "$head" -- $living; }
    check_references "the tree at $head"
    ;;
  *)
    echo "usage: $0 commit-msg <message-file> | range <base> <head>" >&2
    exit 2
    ;;
esac


if [ "$failures" -ne 0 ]; then
  printf 'check-docs: %s problem(s); see CONTRIBUTING.md#documentation\n' "$failures" >&2
  exit 1
fi
