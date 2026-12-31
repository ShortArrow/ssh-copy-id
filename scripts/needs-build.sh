#!/bin/sh
# Answers whether a change needs the jobs that build and test the program.
#
#   git diff --no-renames --raw BASE HEAD | needs-build.sh
#
# Without --no-renames a file moved out of src/ into docs/ is listed under its
# new path alone and would pass for a document.
#
# Reads the changes, one a line, either as raw git lines
# (`:OLDMODE NEWMODE OLDSHA NEWSHA STATUS<TAB>PATH`) or as bare paths, and prints `false` when every
# one is a document: README.md, CHANGELOG.md, CONTRIBUTING.md,
# .github/SECURITY.md, a Markdown file directly in docs/ or in docs/records/.
# No test reads those; the documents job checks them and always runs. It
# prints `true` otherwise, and for a change that names no path, so that an
# answer that cannot be worked out runs every job. A raw line only counts for a
# document when both sides are a regular file that is not executable (mode
# 100644) or absent (000000): a symbolic link, a submodule or an executable
# bit is not a document change.
set -u

is_document() {
  case "$1" in
    README.md | CHANGELOG.md | CONTRIBUTING.md | .github/SECURITY.md) return 0 ;;
    docs/records/*)
      name=${1#docs/records/}
      case "$name" in
        */*) return 1 ;;
        *.md) return 0 ;;
      esac
      return 1
      ;;
    docs/*)
      name=${1#docs/}
      case "$name" in
        */*) return 1 ;;
        *.md) return 0 ;;
      esac
      return 1
      ;;
  esac
  return 1
}

is_plain_mode() {
  case "$1" in
    100644 | 000000) return 0 ;;
  esac
  return 1
}

tab=$(printf '\t')
seen=0
while IFS= read -r path || [ -n "$path" ]; do
  [ -n "$path" ] || continue
  seen=1
  case "$path" in
    :*)
      meta=${path%%"$tab"*}
      path=${path#*"$tab"}
      # shellcheck disable=SC2086
      set -- $meta
      old=${1#:}
      new=${2:-}
      if ! is_plain_mode "$old" || ! is_plain_mode "$new"; then
        echo true
        exit 0
      fi
      ;;
  esac
  if ! is_document "$path"; then
    echo true
    exit 0
  fi
done

if [ "$seen" -eq 1 ]; then
  echo false
else
  echo true
fi
