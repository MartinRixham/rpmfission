#!/bin/bash
# Tests a build of the Flatpak: test.sh <bundle>. Run as root in a privileged
# Fedora container with flatpak, the app's runtime installed.
#
# Installs the bundle, and runs its launcher on a terminal, in the sandbox,
# through flatpak-spawn and the session helper. toolbox is stubbed by one that
# logs its arguments, and podman by a program that reports what reaches it: its arguments, the window's resizes, Ctrl-C and
# the window closing. foot itself needs a Wayland session, so only its
# --version is run.
set -euo pipefail

app=io.github.martinrixham.ZellijToolbox
dnf -y -q install dbus-daemon python3 shadow-utils util-linux > /dev/null
flatpak install -y --noninteractive --reinstall --bundle "$1"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
id tester > /dev/null 2>&1 || useradd -m tester
mkdir -p "$work/bin" "$work/run"
cp "$(dirname "$0")/terminal-test.py" "$work/"

cat > "$work/bin/podman" <<'EOF'
#!/usr/bin/python3
# As rootless podman, two processes: one waits for the other
import os, signal, sys, tty
log = open(os.environ["STUB_LOG"], "a", buffering=1)
args = sys.argv[1:]
log.write(f"podman {args}\n")
if args[0] == "inspect":
    print("toolbox")
if args[0] != "exec" or "--interactive" not in args:
    sys.exit(0)
if os.fork():
    sys.exit(os.waitstatus_to_exitcode(os.wait()[1]))
def size():
    columns, lines = os.get_terminal_size(0)
    return f"{columns}x{lines}"
def closed(*_):
    log.write("closed\n")
    os._exit(0)
signal.signal(signal.SIGWINCH, lambda *_: log.write(f"resized {size()}\n"))
signal.signal(signal.SIGHUP, closed)
tty.setraw(0)
log.write(f"started {size()}\n")
while data := os.read(0, 100):
    log.write(f"read {data}\n")
    if data == b"q":
        os._exit(7)
EOF
cat > "$work/bin/toolbox" <<'EOF'
#!/usr/bin/python3
import os, sys
with open(os.environ["STUB_LOG"], "a") as log:
    log.write(f"toolbox {sys.argv[1:]}\n")
EOF
chmod 755 "$work" "$work/bin" "$work/bin/podman" "$work/bin/toolbox"
chown -R tester "$work"

# The test's container stands in for the host, so the launcher gets a copy of
# the app's files whose zellij-toolbox.sh does not take it for a container
cp -r "$(flatpak info --show-location "$app")/files/share/zellij-toolbox" "$work/share"
sed -i 's|/run/\.containerenv|/run/.containerenv-absent|' "$work/share/zellij-toolbox.sh"
grep -q containerenv-absent "$work/share/zellij-toolbox.sh"
chmod -R a+rX "$work/share"

runuser -u tester -- env -i HOME=/home/tester PATH="$work/bin:/usr/bin" TERM=foot \
    XDG_RUNTIME_DIR="$work/run" STUB_LOG="$work/log" \
    dbus-run-session -- bash -euo pipefail -c '
        flatpak run --command=foot "$1" --version
        python3 "$2/terminal-test.py" "$STUB_LOG" \
            flatpak run --filesystem="$2/share:ro" --env=TOOLBOX_SHARE="$2/share" \
            --command=zellij-toolbox-host "$1" attach "a  b"
    ' bash "$app" "$work"
