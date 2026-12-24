#!/bin/bash
# Tests a build of the Flatpak: test.sh <bundle>. Run as root in a privileged
# Fedora container with flatpak, the app's runtime installed.
#
# Installs the bundle, transcribes speech in its sandbox as the package's test
# does (../tests/30-transcribe.sh), and starts TuxTalk on a virtual X display,
# which has to get its name on the session bus. The desktop's portals, through
# which it gets its keys and types, need a real session and are not tested.
set -euo pipefail

app=io.github.ronb1964.TuxTalk
here=$(realpath "$(dirname "$0")")
dnf -y -q install dbus-daemon glib2 shadow-utils util-linux xorg-x11-server-Xvfb > /dev/null
flatpak install -y --noninteractive --reinstall --bundle "$1"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
id tester > /dev/null 2>&1 || useradd -m tester
mkdir "$work/run"
cp "$here/transcribe-test.py" "$work/"
chown -R tester "$work"
chmod 700 "$work/run"

version=$(sed -nE 's/^Version: +//p' "$here/../tuxtalk.spec")

runuser -u tester -- env -i HOME=/home/tester PATH=/usr/bin XDG_RUNTIME_DIR="$work/run" \
    dbus-run-session -- bash -euo pipefail -c '
        app=$1 work=$2 version=$3
        flatpak run --filesystem="$work:ro" --command=python3 "$app" \
            "$work/transcribe-test.py" "$version"

        Xvfb :99 -screen 0 1280x1024x24 > /dev/null 2>&1 &
        xvfb=$!
        for _ in $(seq 50); do [ -S /tmp/.X11-unix/X99 ] && break; sleep 0.1; done
        DISPLAY=:99 flatpak run "$app" > "$work/run/log" 2>&1 &
        owned=false
        for _ in $(seq 60); do
            owned=$(gdbus call --session --dest org.freedesktop.DBus \
                --object-path /org/freedesktop/DBus \
                --method org.freedesktop.DBus.NameHasOwner io.github.ronb1964.TalkType)
            [ "$owned" != "(true,)" ] || break
            sleep 0.5
        done
        flatpak kill "$app" || true
        kill "$xvfb"
        if [ "$owned" != "(true,)" ]; then
            cat "$work/run/log"
            echo "TuxTalk did not get its name on the session bus"
            exit 1
        fi
        echo "TuxTalk started"
    ' bash "$app" "$work" "$version"
