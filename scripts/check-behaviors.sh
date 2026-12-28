#!/bin/sh
# Fails when a test that docs/behaviors.md cites is missing, renamed, or not a
# test. A cited test is written `path::name`: a file under src/ or tests/ and
# the name of a function marked #[test] in it.
#
#   check-behaviors.sh [<repository root>]
set -u

root=${1:-$(cd "$(dirname "$0")/.." && pwd)}
table="$root/docs/behaviors.md"
refs=$(grep -o '`\(src\|tests\)/[A-Za-z0-9_/.]*\.rs::[A-Za-z0-9_]*`' "$table" | tr -d '`' | sort -u)
if [ -z "$refs" ]; then
  echo "check-behaviors: $table cites no test" >&2
  exit 1
fi

bad=0
count=0
for ref in $refs; do
  count=$((count + 1))
  file=${ref%%::*}
  name=${ref#*::}
  if [ ! -f "$root/$file" ]; then
    echo "check-behaviors: $file does not exist (cited as $ref)" >&2
    bad=1
    continue
  fi
  if ! awk -v name="$name" '
    { line[NR] = $0 }
    $0 ~ "^[ \t]*(pub )?fn " name "\\(" {
      for (i = NR - 1; i >= 1 && i >= NR - 4; i--) {
        if (line[i] ~ /#\[test\]/) { found = 1 }
      }
    }
    END { exit found ? 0 : 1 }
  ' "$root/$file"; then
    echo "check-behaviors: $file has no #[test] function $name" >&2
    bad=1
  fi
done

[ "$bad" -eq 0 ] && echo "check-behaviors: $count cited tests exist"
exit "$bad"
