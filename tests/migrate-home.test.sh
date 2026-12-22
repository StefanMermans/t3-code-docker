#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=SCRIPTDIR/lib.sh
source "$root/tests/lib.sh"
cd "$root"

export COMPOSE_PROJECT_NAME="t3-code-migration-$$"
export COMPOSE_FILE="$root/compose.yml:$root/tests/compose.test.yml"
userdata="${COMPOSE_PROJECT_NAME}_userdata"
worktrees="${COMPOSE_PROJECT_NAME}_worktrees"

cleanup() {
    docker compose down --volumes --rmi local >/dev/null 2>&1 || true
    docker volume rm "$userdata" "$worktrees" >/dev/null 2>&1 || true
}
trap cleanup EXIT

in_home() {
    docker compose run --rm --no-deps -T --entrypoint /bin/sh t3 -ec "$1"
}

legacy() {
    docker compose run --rm --no-deps -T --entrypoint /bin/sh -u root \
        -v "$userdata:/old/userdata" -v "$worktrees:/old/worktrees" t3 -ec "$1"
}

echo "a fresh project"
docker compose build --quiet
bin/migrate-home
assert_fails "does not create legacy volumes" docker volume inspect "$userdata"

echo "never merge or silently replace data"
docker volume create "$userdata" >/dev/null
assert_fails "refuses a missing worktrees volume" bin/migrate-home
assert_fails "does not create the missing source" docker volume inspect "$worktrees"
legacy '
    echo original > /old/userdata/.session
    echo checkout > /old/worktrees/file
    chown -R t3:t3 /old/userdata /old/worktrees
    chmod 700 /old/userdata
    chmod 000 /old/worktrees/file
'
in_home 'mkdir ~/.t3 && touch ~/.t3/keep'
assert_fails "refuses an existing T3 home" bin/migrate-home
in_home 'test -f ~/.t3/keep && mv ~/.t3 ~/.t3-saved'
assert_fails "an unreadable file fails the copy" bin/migrate-home
assert_succeeds "no partial home is published" in_home 'test ! -e ~/.t3'

echo "retry and keep the original volumes"
legacy 'chmod 600 /old/worktrees/file'
bin/migrate-home
in_home '
    grep -qx original ~/.t3/userdata/.session
    stat -c %a ~/.t3/userdata | grep -qx 700
    grep -qx checkout /var/t3/home/worktrees/file
    echo changed > ~/.t3/userdata/.session
'
bin/migrate-home
assert_succeeds "a second deploy keeps newer data" in_home 'grep -qx changed ~/.t3/userdata/.session'
assert_succeeds "the original is intact" legacy 'grep -qx original /old/userdata/.session'
finish
