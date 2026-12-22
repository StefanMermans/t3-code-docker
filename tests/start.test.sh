#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=SCRIPTDIR/lib.sh
source "$root/tests/lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export HOME="$work" PATH="$work:$PATH"

cat > "$work/curl" <<'EOF'
#!/bin/sh
echo download >> "$HOME/requests"
case "$INSTALL" in
    offline) exit 22 ;;
    broken) echo 'exit 1' ;;
    ok) cat <<'INSTALLER'
mkdir -p "$HOME/.local/bin"
printf '%s\n' '#!/bin/sh' 'printf "<%s>\n" "$@"' > "$HOME/.local/bin/t3"
chmod +x "$HOME/.local/bin/t3"
INSTALLER
        ;;
esac
EOF
chmod +x "$work/curl"

export INSTALL=offline
assert_fails "a failed download fails startup" "$root/bin/start"
export INSTALL=broken
assert_fails "a failed install fails startup" "$root/bin/start"
export INSTALL=ok
assert_eq "a retry installs T3 and forwards arguments" "<--host>
<0.0.0.0>
<two words>" "$("$root/bin/start" --host 0.0.0.0 "two words")"
export INSTALL=offline
assert_eq "an existing install starts offline" "<--no-browser>" "$("$root/bin/start" --no-browser)"
assert_eq "only cold starts contact the installer" 3 "$(grep -c download "$work/requests")"
finish
