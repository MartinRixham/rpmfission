#!/bin/bash
# zellij has only the bare binary and its shell completions, and runs. The
# desktop entry and system-wide config are in zellij-toolbox.
set -euo pipefail

dnf -y -q install zellij file > /dev/null

status=0
fail() {
    echo "FAIL: $*"
    status=1
}

echo "== Only the binary and its completions"
extra=$(rpm -ql zellij | grep -vE '^/usr/(bin/zellij$|share/(doc|licenses)/zellij(/|$)|share/(bash-completion|fish|zsh)/|lib/\.build-id(/|$))' || true)
[ -z "$extra" ] || fail "zellij also has: $extra"

echo "== The binary runs"
file -bL /usr/bin/zellij | grep -q ELF || fail "the zellij command is not the bare binary"
zellij --version | grep -q '^zellij ' || fail "zellij does not run"

exit "$status"
