#!/bin/bash
# Tests a build of the Flatpak: test.sh <bundle>. Run as root in a privileged
# Fedora container with flatpak, the app's runtime installed.
#
# Installs the bundle, and opens a document from the home directory in it on a
# virtual X display. MDHero names its window after the document once its
# frontend has loaded and read it. Then turns on the setting to open files in
# the existing window, for which it has to own a name on the session bus, and
# opens a second document from a second launch.
set -euo pipefail

app=com.mdhero.app
here=$(realpath "$(dirname "$0")")
dnf -y -q install dbus-daemon shadow-utils util-linux xdotool xorg-x11-server-Xvfb > /dev/null
flatpak install -y --noninteractive --reinstall --bundle "$1"

version=$(sed -nE 's/^Version: +//p' "$here/../mdhero.spec")
built=$(flatpak info "$app" | sed -nE 's/^ *Version: //p')
if [ "$built" != "$version" ]; then
    echo "The Flatpak's metainfo has version $built, but the spec $version"
    exit 1
fi
if ! grep -q "/v$version/mdhero-$version\.tar\.gz$" "$here/$app.yml"; then
    echo "The Flatpak's manifest does not build the spec's version, $version"
    exit 1
fi

work=$(mktemp -d)
# The document portal's mount can outlast the session
trap 'umount -l "$work/run/doc" 2> /dev/null || true; rm -rf "$work"' EXIT
id tester > /dev/null 2>&1 || useradd -m tester
mkdir "$work/run"
chown -R tester "$work"
chmod 700 "$work/run"

runuser -u tester -- env -i HOME=/home/tester PATH=/usr/bin XDG_RUNTIME_DIR="$work/run" \
    DISPLAY=:99 dbus-run-session -- bash -euo pipefail -c '
        app=$1 work=$2
        printf "# First\n\nSome *text*.\n" > ~/first.md
        printf "# Second\n" > ~/second.md
        config=~/.var/app/$app/config/$app
        mkdir -p "$config"
        echo "{\"openInExistingWindow\": true}" > "$config/window-mode.json"

        Xvfb :99 -screen 0 1280x1024x24 > /dev/null 2>&1 &
        xvfb=$!
        trap "flatpak kill $app 2> /dev/null || true; kill $xvfb" EXIT
        for _ in $(seq 50); do [ -S /tmp/.X11-unix/X99 ] && break; sleep 0.1; done

        # Waits for the window to show the document. The search of xdotool itself
        # leaves out names that are not ASCII, as of the dash in this one
        shows() {
            for _ in $(seq 120); do
                for window in $(xdotool search --name "" 2> /dev/null); do
                    name=$(xdotool getwindowname "$window" 2> /dev/null) || continue
                    [ "$name" != "$1 — MDHero" ] || return 0
                done
                sleep 0.5
            done
            cat "$work/run/log"
            echo "MDHero did not open $1"
            exit 1
        }

        flatpak run "$app" ~/first.md > "$work/run/log" 2>&1 &
        shows first.md
        echo "MDHero opened a document"
        # Exits once it has handed the document over
        timeout 60 flatpak run "$app" ~/second.md >> "$work/run/log" 2>&1
        shows second.md
        echo "MDHero opened a second document in the same window"
    ' bash "$app" "$work"
