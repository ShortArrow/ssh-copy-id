#!/bin/sh
# Fails when docs/behaviors.md does not hold together.
#
#   check-behaviors.sh [<repository root>]
#
# - Every row (`| X-01 | Given | When | Then | Pinned by | Differs |`) has six
#   cells. The row ids of each group run 01, 02, ... without a gap or a repeat,
#   and the line `Rows: A 13, K 14, ...` states how many rows each group has, so
#   a removed row, last one included, shows.
# - Pinned by is `none` or one or more citations `path::name` joined by `<br>`,
#   each written exactly as `src/x.rs::name` or `tests/x.rs::name` in code
#   quotes; anything else, an empty cell included, fails.
# - A cited test is a function marked #[test] in the cited file.
# - Differs is `no` (a pinning test asserts exactly the Then), `yes` (it
#   asserts something else) or `unknown` (nothing pins the row); `no` needs a
#   cited test and `unknown` needs `none`.
set -u

root=${1:-$(cd "$(dirname "$0")/.." && pwd)}
table="$root/docs/behaviors.md"
bad=0
fail() { echo "check-behaviors: $*" >&2; bad=1; }

if ! grep -q '^| [A-Z]-[0-9][0-9] ' "$table"; then
  echo "check-behaviors: $table has no row" >&2
  exit 1
fi

shape=$(awk -F'|' '
  function trim(s) { gsub(/^ +| +$/, "", s); return s }
  /^\| [A-Z]-[0-9][0-9] / {
    id = trim($2); group = substr(id, 1, 1); n = substr(id, 3) + 0
    if (NF != 8) { print "ERR " id " has " (NF - 2) " cells, not 6"; next }
    if (n != last[group] + 1) {
      print "ERR " id " follows " (last[group] ? group "-" sprintf("%02d", last[group]) : "no " group " row") " (a row is missing, repeated or out of order)"
    }
    last[group] = n; count[group]++
    pinned = trim($6); differs = trim($7)
    if (pinned == "") { print "ERR " id " has an empty Pinned by cell" }
    else if (pinned != "none") {
      parts = split(pinned, cite, "<br>")
      for (i = 1; i <= parts; i++) {
        if (cite[i] !~ /^`(src|tests)\/[A-Za-z0-9_\/]+\.rs::[A-Za-z0-9_]+`$/) {
          print "ERR " id " cites " cite[i] ", which is not `src/x.rs::name` or `tests/x.rs::name`"
        } else { gsub(/`/, "", cite[i]); print "CITE " cite[i] }
      }
    }
    if (differs != "no" && differs != "yes" && differs != "unknown") {
      print "ERR " id " has Differs " differs ", not no, yes or unknown"
    } else if (differs == "no" && pinned == "none") {
      print "ERR " id " says Differs no but nothing pins it"
    } else if (differs == "unknown" && pinned != "none") {
      print "ERR " id " says Differs unknown but cites a test"
    }
  }
  END { for (g in count) printf "COUNT %s %d\n", g, count[g] }
' "$table")

printf '%s\n' "$shape" | grep '^ERR ' | while IFS= read -r line; do echo "check-behaviors: ${line#ERR }" >&2; done
if printf '%s\n' "$shape" | grep -q '^ERR '; then bad=1; fi

stated=$(sed -n 's/^Rows: //p' "$table" | head -n 1)
actual=$(printf '%s\n' "$shape" | sed -n 's/^COUNT \(.\) \(.*\)$/\1 \2/p' | sort | awk '{ printf "%s%s %s", (NR > 1 ? ", " : ""), $1, $2 }')
if [ -z "$stated" ]; then
  fail "$table has no line 'Rows: A 13, K 14, ...'"
elif [ "$stated" != "$actual" ]; then
  fail "the table has rows '$actual' but states 'Rows: $stated'"
fi

refs=$(printf '%s\n' "$shape" | sed -n 's/^CITE //p' | sort -u)
count=$(printf '%s\n' "$refs" | grep -c .)
for file in $(printf '%s\n' "$refs" | sed 's/::.*//' | sort -u); do
  if [ ! -f "$root/$file" ]; then
    fail "$file does not exist"
    continue
  fi
  names=$(printf '%s\n' "$refs" | sed -n "s#^$file::##p" | tr '\n' ' ')
  missing=$(awk -v names="$names" '
    BEGIN { n = split(names, want, " "); for (i = 1; i <= n; i++) wanted[want[i]] = 1 }
    { line[NR] = $0 }
    /^[ \t]*(pub )?fn [A-Za-z0-9_]+\(/ {
      name = $0; sub(/^[ \t]*(pub )?fn /, "", name); sub(/\(.*/, "", name)
      for (i = NR - 1; i >= 1 && i >= NR - 4; i--) {
        if (line[i] ~ /#\[test\]/) { found[name] = 1 }
      }
    }
    END { for (w in wanted) if (!(w in found)) print w }
  ' "$root/$file")
  for name in $missing; do
    fail "$file has no #[test] function $name"
  done
done

[ "$bad" -eq 0 ] && echo "check-behaviors: $count cited tests exist"
exit "$bad"
