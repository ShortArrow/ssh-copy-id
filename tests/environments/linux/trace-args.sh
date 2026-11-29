#!/bin/sh
# Runs the CLI with -x against the Linux destination fixture (L02) and checks
# that every ssh run that names the destination has -- just before it (D-25),
# that the key was written, and that it then logs in.
#
#   sh tests/environments/linux/trace-args.sh [path to the ssh-copy-id binary]
#
# The binary defaults to target/debug/ssh-copy-id. Under Git Bash on Windows the
# binary is a Windows program, so the paths it is given are converted with
# cygpath and the askpass program is a .cmd file. Requires Docker and an OpenSSH
# client with SSH_ASKPASS_REQUIRE. The container and the work directory are
# removed on exit.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
binary="${1:-$root/target/debug/ssh-copy-id}"
work=$(mktemp -d)
name="ssh-copy-id-l02-trace-$$"
destination=pwuser@127.0.0.1
cleanup() { docker rm -f "$name" >/dev/null 2>&1 || true; rm -rf "$work"; }
trap cleanup EXIT INT TERM

if command -v cygpath >/dev/null 2>&1; then
    native() { cygpath -w "$1"; }
else
    native() { printf '%s\n' "$1"; }
fi

docker build -q -t ssh-copy-id-l02:local "$here" >/dev/null
ssh-keygen -q -t ed25519 -N '' -C control -f "$work/control"
ssh-keygen -q -t ed25519 -N '' -C traced@test -f "$work/key"
password=$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')
docker run -d --name "$name" -p "127.0.0.1::22" -e PWUSER_PASSWORD="$password" \
    -e CONTROL_PUBLIC_KEY="$(cat "$work/control.pub")" ssh-copy-id-l02:local >/dev/null
port=$(docker port "$name" 22/tcp | head -n 1 | sed 's/.*://')

opts="-F none -o UserKnownHostsFile=$work/known_hosts -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5 -p $port"
i=0
until ssh $opts -o BatchMode=yes -o IdentitiesOnly=yes -i "$work/control" keyuser@127.0.0.1 true 2>/dev/null; do
    i=$((i + 1))
    if [ "$i" -ge 30 ]; then docker logs "$name" >&2; echo "fixture did not accept the control key" >&2; exit 1; fi
    sleep 1
done

mkdir -p "$work/home/.ssh"
if command -v cygpath >/dev/null 2>&1; then
    askpass="$work/askpass.cmd"
    printf '@echo %s\r\n' "$password" > "$askpass"
else
    askpass="$work/askpass"
    printf '#!/bin/sh\necho %s\n' "$password" > "$askpass"
    chmod 700 "$askpass"
fi

status=0
HOME=$(native "$work/home") USERPROFILE=$(native "$work/home") \
    SSH_ASKPASS=$(native "$askpass") SSH_ASKPASS_REQUIRE=force DISPLAY=none \
    "$binary" -x -i "$(native "$work/key")" -F none -p "$port" \
    -o "UserKnownHostsFile=$(native "$work/client_known_hosts")" \
    -o "IdentityFile=$(native "$work/no-identity")" \
    -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5 \
    "$destination" </dev/null >"$work/out" 2>"$work/err" || status=$?
if [ "$status" -ne 0 ]; then cat "$work/out" "$work/err" >&2; echo "ssh-copy-id exited with $status" >&2; exit 1; fi

grep '^+ ssh -V' "$work/err" >/dev/null || { cat "$work/err" >&2; echo "no traced ssh -V" >&2; exit 1; }
echo "ssh on PATH: $(command -v ssh), $(ssh -V 2>&1)"
grep '^+ ssh ' "$work/err" | grep -F " $destination" > "$work/runs" || true
runs=$(wc -l < "$work/runs" | tr -d ' ')
[ "$runs" -gt 0 ] || { cat "$work/err" >&2; echo "no traced ssh run names $destination" >&2; exit 1; }
if grep -v -F -e " -- $destination " "$work/runs" | grep -v -e " -- $destination\$" > "$work/bad"; then
    cut -c1-200 "$work/bad" >&2
    echo "a traced ssh run names $destination without -- just before it" >&2
    exit 1
fi
sed -n 's/^\(+ ssh .* -- '"$destination"'\).*/\1/p' "$work/runs" | sed 's/^/  /'
echo "pass: each of the $runs traced ssh runs that name $destination has -- just before it"

grep -F "Number of key(s) added: 1" "$work/out" >/dev/null || { cat "$work/out" >&2; exit 1; }
# MSYS_NO_PATHCONV keeps Git Bash from rewriting the container path.
installed=$(MSYS_NO_PATHCONV=1 docker exec "$name" cat /home/pwuser/.ssh/authorized_keys)
[ "$installed" = "$(cat "$work/key.pub")" ] || { printf '%s\n' "$installed" >&2; echo "authorized_keys does not hold the key" >&2; exit 1; }
echo "pass: authorized_keys holds the key and nothing else"

[ "$(ssh $opts -o BatchMode=yes -o IdentitiesOnly=yes -i "$work/key" "$destination" id -un)" = pwuser ]
echo "pass: the key logs in as pwuser"
