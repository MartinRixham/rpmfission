#!/bin/bash
# lsc opens its window, and its language servers work: its own, with Fedora's
# Node.js, and Fedora's for C and Rust, and ShellCheck, which it recommends.
set -euo pipefail

# Weak dependencies are left out of other packages, such as Mesa's
dnf -y -q install --setopt=install_weak_deps=False language-server-client \
    cargo clang-tools-extra git-core rust-analyzer ShellCheck \
    dbus-daemon glib2 shadow-utils util-linux xorg-x11-server-Xvfb > /dev/null

# WebKit sandboxes its processes with bubblewrap, which needs user namespaces.
# GitHub's aarch64 runner is Ubuntu 24.04, whose AppArmor denies them to users
# other than root. The setting is the runner's own, so not changed elsewhere
userns=/proc/sys/kernel/apparmor_restrict_unprivileged_userns
if [ "${GITHUB_ACTIONS:-}" = true ] && [ -e "$userns" ]; then
    echo "AppArmor's restriction of user namespaces was $(cat "$userns"); turning it off"
    echo 0 > "$userns"
fi

id tester > /dev/null 2>&1 || useradd -m tester
mkdir "$WORKDIR/run" "$WORKDIR/folders"
cp "$(dirname "$0")"/{servers.js,window.sh} "$WORKDIR/"
chown -R tester "$WORKDIR"
chmod 700 "$WORKDIR/run"

as_tester() {
    runuser -u tester -- env -i HOME=/home/tester LANG=C.UTF-8 PATH=/usr/bin \
        XDG_RUNTIME_DIR="$WORKDIR/run" dbus-run-session -- "$@"
}

status=0
as_tester gjs -m "$WORKDIR/servers.js" /usr/share/lsc "$WORKDIR/folders" \
    JavaScript Python Shell ShellCheck JSON CSS C Rust || status=1
as_tester bash "$WORKDIR/window.sh" lsc || status=1
exit "$status"
