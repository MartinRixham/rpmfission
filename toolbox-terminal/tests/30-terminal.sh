#!/bin/bash
# Installed:
# - An interactive bash of a user on a terminal is replaced by
#   "toolbox enter", after toolbox-terminal-setup for a container it has not
#   set up (created if missing, the prompt linked into it, the host's name
#   recorded, podman.socket enabled, podman-remote installed), and stays on the host for root, NO_TOOLBOX=1, no terminal or
#   a container that cannot start.
# - In Ptyxis it stays on the host and nothing is set up.
# - In the container, prompt.sh gives the prompt bash-color-prompt gives on
#   the host, with the host's name, and podman is a client of the host's.
# toolbox, podman and systemctl are stubbed: the test runs as root in a
# container, which stands in for the host, then for the toolbox container.
set -euo pipefail

dnf -y -q install toolbox-terminal bash-color-prompt python3 shadow-utils util-linux > /dev/null

# The test container stands in for the host: podman's /run/.containerenv is
# a mount that cannot be removed, so the hook looks for another file
sed -i 's|/run/\.containerenv|/run/.containerenv-absent|' /etc/profile.d/toolbox-terminal.sh
grep -q containerenv-absent /etc/profile.d/toolbox-terminal.sh
unset container

id tester > /dev/null 2>&1 || useradd -m tester
stub=$WORKDIR/stub
mkdir -p "$stub" "$WORKDIR/state"
chmod 755 "$WORKDIR" "$stub"
chmod 777 "$WORKDIR/state"
# The container exists when $WORKDIR/state/exists does
cat > "$stub/toolbox" <<'EOF'
#!/bin/bash
echo "toolbox $*" >> "$STUB_LOG"
case "$1 ${*: -1}" in
    "create "*) touch "$STUB_DIR/exists" ;;
    "run true") exit "${STUB_RUN_RC:-0}" ;;
    "enter "*) echo IN-CONTAINER ;;
esac
EOF
cat > "$stub/podman" <<'EOF'
#!/bin/bash
echo "podman $*" >> "$STUB_LOG"
case "$1 $2" in
    "container exists"|"container inspect")
        [ -e "$STUB_DIR/exists" ] || exit 1
        [ "$2" = inspect ] && echo 0123abcd ;;
esac
# Installing podman-remote in the container
[[ "$*" == *podman-remote* ]] && exit "${STUB_PODMAN_RC:-0}"
exit 0
EOF
cat > "$stub/systemctl" <<'EOF'
#!/bin/bash
echo "systemctl $*" >> "$STUB_LOG"
exit "${STUB_PODMAN_RC:-0}"
EOF
printf '#!/bin/sh\necho myhost.example\n' > "$stub/hostname"
chmod 755 "$stub"/*
log=$WORKDIR/log

status=0
fail() {
    echo "FAIL: $*"
    status=1
}

# shell <user> <env...>: an interactive bash on a pseudo-terminal that runs
# "echo ON-HOST" if it is not replaced; prints what it printed
shell() {
    local user=$1
    shift
    : > "$log"
    chmod 666 "$log"
    runuser -u "$user" -- env -i HOME="$(getent passwd "$user" | cut -d: -f6)" \
        PATH="$stub:/usr/bin" TERM=xterm-256color STUB_LOG="$log" STUB_DIR="$WORKDIR/state" "$@" \
        python3 -I -c 'import pty, sys; pty.spawn(sys.argv[1:])' \
        bash -i -c 'echo ON-HOST' < /dev/null 2>&1 | tr -d '\r'
}
logged() {
    grep -q "$@" "$log"
}

echo "== A user's terminal sets up and enters a missing container"
out=$(shell tester)
grep -q IN-CONTAINER <<< "$out" || fail "the container was not entered: $out"
grep -q ON-HOST <<< "$out" && fail "the host shell ran on: $out"
logged -x 'toolbox create -y --image registry.fedoraproject.org/fedora-toolbox:latest --container fedora-toolbox' || fail "the container was not created"
logged 'zz-toolbox-terminal.sh' || fail "the prompt was not linked into the container"
logged -x '.*/etc/toolbox-terminal-host sh myhost.example' || fail "the host's name was not recorded"
logged -x 'systemctl --user enable --now podman.socket' || fail "podman.socket was not enabled"
logged 'dnf -y install podman-remote' || fail "podman-remote was not installed"
logged -x 'toolbox enter fedora-toolbox' || fail "toolbox enter was not run: $(cat "$log")"

echo "== Once set up, it is entered directly"
out=$(shell tester)
grep -q IN-CONTAINER <<< "$out" || fail "the container was not entered: $out"
logged 'podman exec' && fail "the container was set up again: $(cat "$log")"

echo "== TOOLBOX_CONTAINER names the container"
shell tester TOOLBOX_CONTAINER=work > /dev/null
logged -x 'toolbox enter work' || fail "TOOLBOX_CONTAINER was not entered: $(cat "$log")"

echo "== Ptyxis: stays on the host"
out=$(shell tester PTYXIS_VERSION=50.1)
grep -q ON-HOST <<< "$out" || fail "the host shell did not run in Ptyxis: $out"
[ -s "$log" ] && fail "toolbox or podman was run in Ptyxis: $(cat "$log")"

echo "== Ptyxis: a missing container is not created"
rm "$WORKDIR/state/exists"
out=$(shell tester PTYXIS_VERSION=50.1)
grep -q ON-HOST <<< "$out" || fail "the host shell did not run in Ptyxis: $out"
[ -s "$log" ] && fail "toolbox or podman was run in Ptyxis: $(cat "$log")"

echo "== A removed container is created again outside Ptyxis"
out=$(shell tester)
grep -q IN-CONTAINER <<< "$out" || fail "the container was not entered: $out"
logged -x 'toolbox create -y --image registry.fedoraproject.org/fedora-toolbox:latest --container fedora-toolbox' || fail "the container was not created again"

echo "== Entered even if podman could not be set up"
rm -r /home/tester/.local/state/toolbox-terminal
out=$(shell tester STUB_PODMAN_RC=1)
grep -q IN-CONTAINER <<< "$out" || fail "the container was not entered: $out"
grep -q 'could not enable podman.socket' <<< "$out" || fail "no warning about podman.socket: $out"
grep -q 'could not install podman-remote' <<< "$out" || fail "no warning about podman-remote: $out"

for case in "root" "tester NO_TOOLBOX=1" "tester STUB_RUN_RC=1"; do
    echo "== Stays on the host: $case"
    # shellcheck disable=SC2086
    out=$(shell $case)
    grep -q ON-HOST <<< "$out" || fail "$case: the host shell did not run: $out"
    grep -q IN-CONTAINER <<< "$out" && fail "$case: the container was entered: $out"
done

echo "== No terminal: stays on the host"
out=$(runuser -u tester -- env PATH="$stub:/usr/bin" TERM=xterm STUB_LOG="$log" STUB_DIR="$WORKDIR/state" \
    bash -i -c 'echo ON-HOST' < /dev/null 2>&1)
grep -q ON-HOST <<< "$out" || fail "without a terminal, the host shell did not run: $out"

echo "== The prompt in the container"
# prompt [<env>...]: the prompt of an interactive login bash of the user
prompt() {
    runuser -u tester -- env -i HOME=/home/tester PATH=/usr/bin TERM=xterm-256color \
        COLORTERM=truecolor "$@" bash -l -i -c 'echo "${PS1@P}"' 2> /dev/null | tail -1
}
want=$(prompt NO_TOOLBOX=1 | sed "s/@${HOSTNAME%%.*}/@myhost/")
# Now the toolbox container, set up as toolbox-terminal-setup does, with the
# host at /run/host
touch /run/.toolboxenv
mkdir -p /run/host/etc/profile.d /run/host/usr/share
cp /etc/profile.d/bash-color-prompt.sh /run/host/etc/profile.d/
ln -sfn /usr/share/toolbox-terminal /run/host/usr/share/toolbox-terminal
ln -sfn /run/host/usr/share/toolbox-terminal/prompt.sh /etc/profile.d/zz-toolbox-terminal.sh
echo myhost.example > /etc/toolbox-terminal-host
got=$(prompt container=oci)
[ "$got" = "$want" ] || fail "the prompt is not the host's: $(cat -v <<< "$got") != $(cat -v <<< "$want")"
grep -q 'tester@myhost' <<< "$got" || fail "the prompt does not show the host's name: $(cat -v <<< "$got")"
got=$(prompt container=oci VTE_VERSION=8000)
grep -q $'\e\]133;A' <<< "$got" || fail "the prompt lost the VTE marks: $(cat -v <<< "$got")"

echo "== podman in the container is a client of the host's"
rc=0
got=$(runuser -u tester -- env -i PATH=/usr/bin /usr/share/toolbox-terminal/bin/podman ps 2>&1) || rc=$?
[ "$rc" -eq 127 ] || fail "without podman-remote, podman exited with $rc"
grep -q toolbox-terminal-setup <<< "$got" || fail "without podman-remote, podman does not say what to do: $got"
printf '#!/bin/sh\nprintf "<%%s>" "$CONTAINER_HOST" "$@"\nexit 7\n' > "$stub/podman-remote"
chmod 755 "$stub/podman-remote"
sock=unix:///run/user/$(id -u tester)/podman/podman.sock
# With and without a prompt, and once only in the PATH of a nested shell
for opts in "-l -i" "-l"; do
    rc=0
    # shellcheck disable=SC2086
    got=$(runuser -u tester -- env -i HOME=/home/tester PATH="$stub:/usr/bin" TERM=xterm container=oci \
        bash $opts -c 'podman run "a  b"' 2> /dev/null) || rc=$?
    [ "$got" = "<$sock><run><a  b>" ] || fail "bash $opts: podman is not a client of the host's: $got"
    [ "$rc" -eq 7 ] || fail "bash $opts: podman's exit status was lost: $rc"
done
got=$(runuser -u tester -- env -i HOME=/home/tester PATH=/usr/bin TERM=xterm container=oci \
    bash -l -c 'printenv CONTAINER_HOST' 2> /dev/null) || true
[ "$got" = "$sock" ] || fail "CONTAINER_HOST is not the host's socket: $got"
got=$(runuser -u tester -- env -i PATH="$stub:/usr/bin" CONTAINER_HOST=ssh://other \
    /usr/share/toolbox-terminal/bin/podman ps) || true
[ "$got" = "<ssh://other><ps>" ] || fail "the user's CONTAINER_HOST was lost: $got"
n=$(runuser -u tester -- env -i HOME=/home/tester PATH=/usr/bin TERM=xterm container=oci \
    bash -l -c 'bash -l -c "echo \$PATH"' | tr : '\n' | grep -c toolbox-terminal/bin)
[ "$n" -eq 1 ] || fail "podman's directory is in PATH $n times"

rm /run/.toolboxenv /etc/profile.d/zz-toolbox-terminal.sh /etc/toolbox-terminal-host

exit "$status"
