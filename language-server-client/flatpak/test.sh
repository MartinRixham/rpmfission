#!/bin/bash
# Tests a build of the Flatpak: test.sh <bundle>. Run as root in a privileged
# Fedora container with flatpak, the app's runtime installed.
#
# Installs the bundle, runs its language servers from the sandbox, which starts
# them on the host through the session helper, and opens its window on a virtual
# X display.
set -euo pipefail

app=io.github.martinrixham.lsc
here=$(realpath "$(dirname "$0")")
dnf -y -q install --setopt=install_weak_deps=False cargo dbus-daemon glib2 \
    shadow-utils util-linux xorg-x11-server-Xvfb > /dev/null
flatpak install -y --noninteractive --reinstall --bundle "$1"

version=$(sed -nE 's/^Version: +//p' "$here/../language-server-client.spec")
prakriti=$(sed -nE 's/^%global prakriti_version +//p' "$here/../language-server-client.spec")
built=$(flatpak info "$app" | sed -nE 's/^ *Version: //p')
if [ "$built" != "$version" ]; then
    echo "The Flatpak's metainfo has version $built, but the spec $version"
    exit 1
fi
for file in "v$version/language-server-client-$version.tar.gz" "v$prakriti/prakriti-$prakriti.tar.xz"; do
    if ! grep -qF "/$file" "$here/$app.yml"; then
        echo "The Flatpak's manifest does not build the spec's version: $file"
        exit 1
    fi
done

work=$(mktemp -d)
# The document portal's mount can outlast the session
trap 'umount -l "$work/run/doc" 2> /dev/null || true; rm -rf "$work"' EXIT
id tester > /dev/null 2>&1 || useradd -m tester
mkdir "$work/run"
cp "$here"/../tests/{servers.js,window.sh} "$work/"
# The sandbox has its own /tmp, but the home directory is the host's
install -d -o tester /home/tester/lsc-test
install -o tester -m 0644 "$work/servers.js" /home/tester/lsc-test/
chown -R tester "$work"
chmod 700 "$work/run"

as_tester() {
    runuser -u tester -- env -i HOME=/home/tester LANG=C.UTF-8 PATH=/usr/bin \
        XDG_RUNTIME_DIR="$work/run" dbus-run-session -- "$@"
}

# clangd is not included for Arm
languages=(JavaScript Python Shell ShellCheck JSON CSS Rust)
[ "$(uname -m)" != x86_64 ] || languages+=(C)

status=0
as_tester flatpak run --command=gjs "$app" -m /home/tester/lsc-test/servers.js \
    /app/share/lsc /home/tester/lsc-test "${languages[@]}" || status=1
as_tester bash "$work/window.sh" flatpak run "$app" || status=1
exit "$status"
