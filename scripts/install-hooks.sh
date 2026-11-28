#!/bin/sh
# Installs the commit-msg hook that runs check-docs.sh on every commit in this
# clone. The hook goes where git keeps the hooks every worktree shares; a
# global core.hooksPath that calls the repository's own hooks reaches it there.
# A hook this script installed earlier is replaced; any other commit-msg hook is
# left alone.
set -eu

hooks="$(git rev-parse --git-common-dir)/hooks"
hook="$hooks/commit-msg"
marker='# Installed by scripts/install-hooks.sh.'
# A branch without check-docs.sh has no rules for it to check yet.
check='check="$(git rev-parse --show-toplevel)/scripts/check-docs.sh"
if [ ! -e "$check" ]; then
  echo "commit-msg: scripts/check-docs.sh is not on this branch; nothing to check" >&2
  exit 0
fi
if [ ! -f "$check" ] || [ ! -r "$check" ]; then
  echo "commit-msg: scripts/check-docs.sh is here but cannot be read as a file" >&2
  exit 1
fi
sh "$check" commit-msg "$1" || exit 1'

if [ -e "$hook" ] && [ "$(sed -n 2p "$hook")" != "$marker" ]; then
  echo "install-hooks: $hook exists and is not this hook; append these lines to it instead:" >&2
  printf '%s\n' "$check" | sed 's/^/  /' >&2
  exit 1
fi
mkdir -p "$hooks"
printf '#!/bin/sh\n%s\n%s\n' "$marker" "$check" > "$hook"
chmod +x "$hook"
echo "install-hooks: installed $hook"
