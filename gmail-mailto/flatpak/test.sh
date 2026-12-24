#!/bin/bash
# Tests a build of the Flatpak: test.sh <bundle>. Run as root in a privileged
# Fedora container with flatpak, the app's runtime installed.
#
# Installs the bundle, makes it the default for mailto: links, and opens one as
# an app on the host would. The portal that opens Gmail in the browser is
# stubbed by portal-stub.py, which logs the link that reaches it.
set -euo pipefail

app=io.github.martinrixham.GmailMailto
here=$(realpath "$(dirname "$0")")
dnf -y -q install dbus-daemon glib2 python3-gobject-base shadow-utils util-linux xdg-utils > /dev/null
flatpak install -y --noninteractive --reinstall --bundle "$1"

version=$(sed -nE 's/^Version: +//p' "$here/../gmail-mailto.spec")
built=$(flatpak info "$app" | sed -nE 's/^ *Version: //p')
if [ "$built" != "$version" ]; then
    echo "The Flatpak's metainfo has version $built, but the spec $version"
    exit 1
fi

work=$(mktemp -d)
# The document portal's mount can outlast the session
trap 'umount -l "$work/run/doc" 2> /dev/null || true; rm -rf "$work"' EXIT
id tester > /dev/null 2>&1 || useradd -m tester
mkdir "$work/run"
cp "$here/portal-stub.py" "$work/"
touch "$work/log"
chown -R tester "$work"
chmod 700 "$work/run"

runuser -u tester -- env -i HOME=/home/tester PATH=/usr/bin XDG_RUNTIME_DIR="$work/run" \
    XDG_DATA_DIRS=/var/lib/flatpak/exports/share:/usr/local/share:/usr/share \
    dbus-run-session -- bash -euo pipefail -c '
        app=$1 work=$2
        python3 "$work/portal-stub.py" "$work/log" &
        stub=$!
        trap "kill $stub" EXIT
        gdbus wait --session --timeout 30 org.freedesktop.portal.Desktop

        # Waits for the portal to be asked for the link, and nothing else
        opened() {
            for _ in $(seq 60); do [ ! -s "$work/log" ] || break; sleep 0.5; done
            if [ "$(cat "$work/log")" != "$1" ]; then
                echo "Expected $1, but the portal got:"
                cat "$work/log"
                exit 1
            fi
            : > "$work/log"
        }

        mkdir -p ~/.config
        xdg-mime default "$app.desktop" x-scheme-handler/mailto
        gio open "mailto:a@example.com?subject=Hi%20there&body=x%26y"
        opened "https://mail.google.com/mail/?extsrc=mailto&url=mailto%3Aa%40example.com%3Fsubject%3DHi%2520there%26body%3Dx%2526y"
        echo "A mailto: link opened in Gmail"

        flatpak run "$app"
        opened "https://mail.google.com/mail/?view=cm"
        echo "Launched without a link, it opened an empty message"
    ' bash "$app" "$work"
