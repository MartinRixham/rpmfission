#!/bin/bash
# zellij-toolbox does not bring in zellij, as it installs it in the container;
# root's runs the host's, or says that it is not there.
# zellij-toolbox runs a user's zellij in the container of that name: created
# by Toolbx from fedora-toolbox:latest the first time, with CONTAINER_HOST and a
# podman connection set, and entered directly after that. Older containers, not
# Toolbx's, are still used. zellij is installed in it, and
# the host's config copied to it, as the Flatpak shares it. A failed setup is
# started over. Root's runs on the host. podman, toolbox and systemctl are
# stubbed, as the test runs in a container.
set -euo pipefail

dnf -y -q install zellij-toolbox shadow-utils util-linux > /dev/null

status=0
fail() {
    echo "FAIL: $*"
    status=1
}

echo "== Root, and in a container: run directly"
rpm -q zellij > /dev/null && fail "zellij-toolbox brings in zellij"
rc=0
zellij-toolbox --version 2> "$WORKDIR/stderr" || rc=$?
[ "$rc" -eq 1 ] || fail "exit $rc, not 1, without zellij"
grep -q 'dnf install zellij' "$WORKDIR/stderr" || fail "no advice to install zellij"
dnf -y -q install zellij > /dev/null
zellij-toolbox --version | grep -q '^zellij ' || fail "zellij does not run directly"

# The test container stands in for the host
sed -i 's|/run/\.containerenv|/run/.containerenv-absent|' /usr/bin/zellij-toolbox
grep -q containerenv-absent /usr/bin/zellij-toolbox

id tester > /dev/null 2>&1 || useradd -m tester
export STUB_DIR=$WORKDIR/state
stub=$WORKDIR/stub
mkdir -p "$stub" "$STUB_DIR"
chmod 755 "$WORKDIR" "$stub"
chown tester "$STUB_DIR"
cat > "$stub/podman" <<'EOF2'
#!/bin/bash
{ printf '<%s>' "$@"; echo; } >> "$STUB_DIR/log"
case "$1" in
    container) [ -e "$STUB_DIR/exists" ] ;;
    rename) touch "$STUB_DIR/exists" ;;
    inspect) [ -n "${STUB_OLD:-}" ] && echo /run/podman-init || echo toolbox ;;
esac
EOF2
cat > "$stub/toolbox" <<'EOF2'
#!/bin/bash
{ printf '<%s>' toolbox "$@"; echo; } >> "$STUB_DIR/log"
[ "$1" != run ] || exit "${STUB_SETUP_RC:-0}"
EOF2
printf '#!/bin/bash\necho "systemctl $*" >> "$STUB_DIR/log"\n' > "$stub/systemctl"
chmod 755 "$stub"/*

# run [<env>...]: the user runs "zellij-toolbox attach 'a  b'"
run() {
    rm -f "$STUB_DIR/log"
    runuser -u tester -- env -i HOME=/home/tester PATH="$stub:/usr/bin" TERM=foot \
        XDG_RUNTIME_DIR="$STUB_DIR" STUB_DIR="$STUB_DIR" "$@" \
        zellij-toolbox attach "a  b" < /dev/null
}
logged() {
    grep -qF -- "$1" "$STUB_DIR/log" || fail "not run: $1; but: $(cat "$STUB_DIR/log")"
}

echo "== A failed setup"
run STUB_SETUP_RC=1 2> /dev/null && fail "a failed setup was ignored"
grep -q '^<rename>' "$STUB_DIR/log" && fail "the container is used after a failed setup"

echo "== The first start"
run > /dev/null || fail "the first start failed"
logged '<pull><--quiet><registry.fedoraproject.org/fedora-toolbox:latest>'
logged '<toolbox><--assumeyes><create><--image><registry.fedoraproject.org/fedora-toolbox:latest><zellij-toolbox-setup>'
logged '<toolbox><run><--container><zellij-toolbox-setup><sudo><sh><-c>'
logged "<CONTAINER_HOST=unix://$STUB_DIR/podman/podman.sock>"
logged '[engine.service_destinations.local]'
logged '/etc/profile.d/zellij-toolbox.sh'
logged "<sh><$STUB_DIR/podman/podman.sock>"
logged 'dnf -y install podman-remote zellij'
logged 'install_weak_deps=False install systemd polkit'
logged 'addrepo --from-repofile=https://martinrixham.github.io/rpmfission/rpmfission.repo'
logged 'systemctl --user enable --now podman.socket'
logged '<rename><zellij-toolbox-setup><zellij-toolbox>'
logged '<attach><a  b>'
logged 'pane_frame_style "full"'

echo "== Later starts"
run || fail "a later start failed"
grep -q '^<create>' "$STUB_DIR/log" && fail "the container was created again"
logged '<toolbox><run><--container><zellij-toolbox><sudo><sh><-c>'
logged '<exec><--user><tester>'
logged '[ ! -x /usr/bin/systemctl ]'
logged 'exec flatpak-spawn --host flatpak "$@"'
logged 'container= prompt_default_setup_checked'
logged 'PROMPT_USERHOST=${PROMPT_USERHOST//\\h/fedora}'
logged '<TERM=foot>'
logged 'pane_frame_style "full"'
logged '<attach><a  b>'

echo "== An older container, not Toolbx's"
run STUB_OLD=1 2> "$WORKDIR/stderr" || fail "a start with an older container failed"
grep -q 'podman rm -f zellij-toolbox' "$WORKDIR/stderr" || fail "no advice to replace it"
grep -q '^<toolbox>' "$STUB_DIR/log" && fail "toolbox was used on an older container"
logged '<start><zellij-toolbox>'
logged '<exec><--user><root><zellij-toolbox>'
logged '<attach><a  b>'

echo "== The config the Flatpak passes"
run TOOLBOX_CONFIG=from-the-flatpak || fail "a start with the Flatpak's config failed"
grep -q from-the-flatpak "$STUB_DIR/log" && fail "the host's config is not preferred"
mv /etc/zellij/config.kdl "$WORKDIR/config.kdl"
run TOOLBOX_CONFIG=from-the-flatpak || fail "a start without the host's config failed"
logged '<from-the-flatpak>'
mv "$WORKDIR/config.kdl" /etc/zellij/config.kdl

echo "== The prompt the Flatpak passes"
run TOOLBOX_PROMPT=prompt-from-the-flatpak || fail "a start with the Flatpak's prompt failed"
logged '<prompt-from-the-flatpak>'

exit "$status"
