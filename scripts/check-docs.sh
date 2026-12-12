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
# every U-xx one in both versions of the definitions. Every relative link in a
# tracked Markdown file, outside code, names a file or directory in the tree,
# and its anchor names a heading of the Markdown file it points at, spelled as
# GitHub spells heading anchors. Only the documents index, the validation
# matrix, the changelog and the records themselves link into docs/records/.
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


# Reads one Markdown file, named file, and prints a tab-separated line for each
# heading, "H", file and its anchor, and for each relative link outside fenced,
# indented and inline code, "L", file, line number, target, anchor and the link
# as written. A relative link is the target of an inline link, title aside, of
# a reference definition, or of an HTML href. The target is resolved from the
# directory of file: the file itself for a bare anchor, and empty for the top.
# A URL of a file or directory of this repository on GitHub, at any ref, prints
# "U", file, line number, its path in the tree, an empty anchor and the URL. A heading's anchor is spelled as
# GitHub spells it: lowercased, punctuation dropped, spaces turned into
# hyphens, and "-1", "-2" appended to repeats. Of non-ASCII punctuation, only
# the Japanese marks listed are dropped.
scan_program='
  function resolve(target,   n, part, i, k, kept, out, dir) {
    if (target == "") return file
    if (target ~ /^\//) target = substr(target, 2)
    else { dir = file; sub(/[^\/]*$/, "", dir); target = dir target }
    n = split(target, part, "/"); k = 0
    for (i = 1; i <= n; i++) {
      if (part[i] == "" || part[i] == ".") continue
      if (part[i] == "..") { if (k > 0) k--; continue }
      kept[++k] = part[i]
    }
    out = ""
    for (i = 1; i <= k; i++) out = out (i > 1 ? "/" : "") kept[i]
    return out
  }
  function anchor_of(h,   n, i, jp) {
    sub(/^#+ +/, "", h); sub(/ +#+ *$/, "", h); sub(/ +$/, "", h)
    h = tolower(h)
    gsub(/[!-,.\/:-@[-^`{-~]/, "", h)
    n = split("・ 、 。 （ ） 「 」 『 』 ： ， ！ ？", jp, " ")
    for (i = 1; i <= n; i++) gsub(jp[i], "", h)
    gsub(/ /, "-", h)
    return seen[h]++ ? h "-" (seen[h] - 1) : h
  }
  function decode(s,   out, i, h, c) {
    out = ""
    while ((i = index(s, "%")) > 0) {
      h = tolower(substr(s, i + 1, 2))
      c = (index("0123456789abcdef", substr(h, 1, 1)) - 1) * 16 + index("0123456789abcdef", substr(h, 2, 1)) - 1
      if (h ~ /^[2-7][0-9a-f]$/) { out = out substr(s, 1, i - 1) sprintf("%c", c); s = substr(s, i + 3) }
      else { out = out substr(s, 1, i); s = substr(s, i + 1) }
    }
    return out s
  }
  function unescape(s,   out, i, ref, c) {
    out = ""
    while ((i = index(s, "\\")) > 0 && i < length(s)) {
      out = out substr(s, 1, i - 1) substr(s, i + 1, 1); s = substr(s, i + 2)
    }
    s = out s; out = ""
    while (match(s, /&#([0-9]+|[xX][0-9a-fA-F]+);/)) {
      ref = tolower(substr(s, RSTART + 2, RLENGTH - 3)); c = 0
      if (ref ~ /^x/) { ref = substr(ref, 2); while (ref != "") { c = c * 16 + index("0123456789abcdef", substr(ref, 1, 1)) - 1; ref = substr(ref, 2) } }
      else c = ref + 0
      out = out substr(s, 1, RSTART - 1) (c > 32 && c < 127 ? sprintf("%c", c) : substr(s, RSTART, RLENGTH))
      s = substr(s, RSTART + RLENGTH)
    }
    return out s
  }
  function emit(link,   target, anchor) {
    if (link == "" || link ~ /^[A-Za-z][A-Za-z0-9+.-]*:/) return
    target = unescape(link); anchor = ""
    if (index(target, "#")) {
      anchor = substr(target, index(target, "#") + 1)
      target = substr(target, 1, index(target, "#") - 1)
    }
    target = decode(target)
    sub(/\/$/, "", target)
    printf "L\t%s\t%d\t%s\t%s\t%s\n", file, NR, resolve(target), anchor, link
  }
  function target_of(rest) {
    sub(/^[ \t]*/, "", rest)
    if (rest ~ /^</) return index(rest, ">") ? substr(rest, 2, index(rest, ">") - 2) : ""
    match(rest, /^[^ \t)]*/)
    return substr(rest, 1, RLENGTH)
  }
  function emit_repository_urls(line,   low, url, path) {
    low = tolower(line)
    while (match(low, /https?:\/\/(www\.)?github\.com\/shortarrow\/ssh-copy-id\/(blob|blame|tree|raw)\/[^ \t<>"\047)#?]*/)) {
      url = substr(line, RSTART, RLENGTH)
      line = substr(line, RSTART + RLENGTH); low = substr(low, RSTART + RLENGTH)
      path = url
      sub(/^[^:]*:\/\/[^\/]*\/[^\/]*\/[^\/]*\/[^\/]*\//, "", path)
      printf "U\t%s\t%d\t%s\t\t%s\n", file, NR, resolve("/" decode(path)), url
    }
  }
  function html_targets(line,   value) {
    while (match(line, /[Hh][Rr][Ee][Ff][ \t]*=[ \t]*("[^"]*"|\047[^\047]*\047|[^ \t>"\047]+)/)) {
      value = substr(line, RSTART, RLENGTH)
      line = substr(line, RSTART + RLENGTH)
      sub(/^[^=]*=[ \t]*/, "", value)
      if (value ~ /^["\047]/) value = substr(value, 2, length(value) - 2)
      emit(value)
    }
  }
  function without_comments(line,   out, i) {
    out = ""
    while (1) {
      if (in_comment) {
        if (!(i = index(line, "-->"))) return out
        line = substr(line, i + 3); in_comment = 0
      }
      if (!(i = index(line, "<!--"))) return out line
      out = out substr(line, 1, i - 1); line = substr(line, i + 4); in_comment = 1
    }
  }
  function fence_run(s,   run) {
    if (!match(s, /^[ \t]*(````*|~~~~*)/)) return ""
    run = substr(s, RSTART, RLENGTH); sub(/^[ \t]*/, "", run)
    fence_rest = substr(s, RSTART + RLENGTH)
    return run
  }
  NR == 1 { after_blank = 1 }
  { sub(/\r$/, "") }
  /^[ \t]*$/ { after_blank = 1; pending_inline = pending_definition = 0; next }
  fenced {
    run = fence_run($0)
    if (substr(run, 1, 1) == fence_char && length(run) >= fence_length && fence_rest ~ /^[ \t]*$/) fenced = 0
    next
  }
  in_comment && !index($0, "-->") { next }
  /^(    |\t)/ && (in_code || (after_blank && !in_list)) { in_code = 1; after_blank = 0; next }
  { in_code = 0 }
  /^ ? ? ?([-*+]|[0-9]+[.)])[ \t]/ { in_list = 1 }
  after_blank && /^ ? ? ?[^ \t]/ && !/^ ? ? ?([-*+]|[0-9]+[.)])[ \t]/ { in_list = 0 }
  { after_blank = 0; run = fence_run($0) }
  run != "" && !(run ~ /^`/ && index(fence_rest, "`")) {
    fenced = 1; fence_char = substr(run, 1, 1); fence_length = length(run); next
  }
  /^#+ / { printf "H\t%s\t%s\n", file, anchor_of($0) }
  {
    line = $0
    while ((i = index(line, "\\`")) > 0) line = substr(line, 1, i - 1) substr(line, i + 2)
    gsub(/``([^`]|`[^`])*``/, "", line)
    gsub(/`[^`]*`/, "", line)
    line = without_comments(line)
    if (pending_inline || pending_definition) emit(target_of(line))
    pending_inline = pending_definition = 0
    emit_repository_urls(line)
    html_targets(line)
    definition = line
    sub(/^([ \t]*(>|[-*+][ \t]|[0-9]+[.)][ \t]))*[ \t]*/, "", definition)
    if (match(definition, /^\[[^]^][^]]*\]:/)) {
      definition = substr(definition, RSTART + RLENGTH)
      if (definition ~ /^[ \t]*$/) pending_definition = 1
      else emit(target_of(definition))
    }
    while (match(line, /\]\(/)) {
      line = substr(line, RSTART + 2)
      if (line ~ /^[ \t]*$/) pending_inline = 1
      else emit(target_of(line))
    }
  }'

# Reads the tree's paths, then the lines scan_program printed, and prints a
# problem for each link whose target is not a file or directory of the tree,
# whose anchor is not a heading of the Markdown file it points at, or that
# leads into docs/records/ from a document that may not.
judge_program='
  FNR == NR {
    present[$0] = 1
    n = split($0, part, "/"); dir = ""
    for (i = 1; i < n; i++) { dir = dir (i > 1 ? "/" : "") part[i]; present[dir] = 1 }
    next
  }
  $1 == "H" { heading[$2 "\t" $3] = 1; next }
  $1 == "L" || $1 == "U" { links[++count] = $0 }
  END {
    for (i = 1; i <= count; i++) {
      split(links[i], f, "\t")
      if (f[1] == "U") ;
      else if (f[4] != "" && !(f[4] in present))
        printf "%s:%s links to %s, which is not in the tree\n", f[2], f[3], f[6]
      else if (f[5] != "" && f[4] ~ /\.md$/ && !((f[4] "\t" f[5]) in heading))
        printf "%s:%s links to %s, which has no such heading\n", f[2], f[3], f[6]
      if ((f[1] == "U" ? f[4] ~ /(^|\/)docs\/records(\/|$)/ : f[4] ~ /^docs\/records(\/|$)/) && f[2] !~ /^docs\/records\// &&
          f[2] != "docs/README.md" && f[2] != "docs/validation.md" && f[2] != "CHANGELOG.md")
        printf "%s:%s links to %s, a record; only docs/README.md, docs/validation.md, CHANGELOG.md and the records themselves link into docs/records/\n", f[2], f[3], f[6]
    }
  }'

# Every relative link in a tracked Markdown file names something in the tree,
# and its anchor a heading there. Reads the tree's files from `tree_paths`.
check_links() {
  label=$1
  tree_paths > "$scratch/paths"
  grep '\.md$' "$scratch/paths" | while IFS= read -r file; do
    show "$file" | awk -v file="$file" "$scan_program"
  done > "$scratch/scan"
  problems=$(awk -F '\t' "$judge_program" "$scratch/paths" "$scratch/scan")
  while IFS= read -r problem; do
    [ -n "$problem" ] && complain "$label: $problem"
  done <<EOF
$problems
EOF
}

case ${1:-} in
  commit-msg)
    [ $# -eq 2 ] || { echo "usage: $0 commit-msg <message-file>" >&2; exit 2; }
    changed_paths() { git diff --cached --name-only; }
    diff_of() { git diff --cached -U0 -- "$1"; }
    show() { git show ":$1" 2>/dev/null; }
    has_file() { git cat-file -e ":$1" 2>/dev/null || git cat-file -e "HEAD:$1" 2>/dev/null; }
    mentioned_ids() { git grep --cached -w -o -h -E '[DOU]-[0-9]{2}' -- $living; }
    tree_paths() { git ls-files --cached -z | tr '\0' '\n'; }
    check_change "the staged change" "$2"
    check_references "the staged tree"
    check_links "the staged tree"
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
    tree_paths() { git ls-tree -r -z --name-only "$head" | tr '\0' '\n'; }
    check_references "the tree at $head"
    check_links "the tree at $head"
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
