#!/bin/bash
# Checks that lsc's window opens, on a virtual X display, and that its page
# loads, which adds its actions to the window:
#
#   window.sh <command>...
#
# Run on a session bus. Used by 30-app.sh and the Flatpak's test.sh.
set -euo pipefail

log=$(mktemp)
Xvfb :99 -screen 0 1280x1024x24 > /dev/null 2>&1 &
xvfb=$!
trap 'kill $(jobs -p) 2> /dev/null || true; rm -f "$log"' EXIT
for _ in $(seq 50); do [ -S /tmp/.X11-unix/X99 ] && break; sleep 0.1; done
kill -0 "$xvfb"

DISPLAY=:99 GDK_BACKEND=x11 "$@" > "$log" 2>&1 &
for _ in $(seq 120); do
    # The last one the page adds
    if gdbus call --session --dest io.github.martinrixham.lsc \
        --object-path /io/github/martinrixham/lsc/window/1 \
        --method org.gtk.Actions.List 2> /dev/null | grep -q "'confirm-close'"; then
        echo "lsc opened its window"
        exit 0
    fi
    sleep 0.5
done
cat "$log"
echo "FAIL: lsc did not open its window"
exit 1
