#!/bin/sh
# Installs the commit-msg hook that runs check-docs.sh on every commit in this
# clone. The hook goes where git keeps the hooks every worktree shares; a
# global core.hooksPath that calls the repository's own hooks reaches it there.
# An existing commit-msg hook other than this one is left alone.
set -eu

hooks="$(git rev-parse --git-common-dir)/hooks"
hook="$hooks/commit-msg"
body='#!/bin/sh
# Installed by scripts/install-hooks.sh.
exec sh "$(git rev-parse --show-toplevel)/scripts/check-docs.sh" commit-msg "$1"'

if [ -e "$hook" ] && [ "$(cat "$hook")" != "$body" ]; then
  echo "install-hooks: $hook exists and is not this hook; add this line to it instead:" >&2
  echo "  sh \"\$(git rev-parse --show-toplevel)/scripts/check-docs.sh\" commit-msg \"\$1\" || exit 1" >&2
  exit 1
fi
mkdir -p "$hooks"
printf '%s\n' "$body" > "$hook"
chmod +x "$hook"
echo "install-hooks: installed $hook"
