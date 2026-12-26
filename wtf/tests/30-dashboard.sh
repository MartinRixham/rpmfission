#!/bin/bash
# Installed, wtfutil draws a dashboard on a terminal: its own first-run
# config, and one with modules that need no network.
set -euo pipefail

dnf -y -q install wtf tmux > /dev/null
export LANG=C.UTF-8

status=0
fail() {
    echo "FAIL: $*"
    status=1
}

# shows <text> <wtfutil args>...: whether the dashboard comes to show the text
shows() {
    local text=$1 screen='' i
    shift
    tmux -L wtf new-session -d -x 120 -y 40 "wtfutil $* 2>&1; echo EXITED; sleep 60"
    for i in $(seq 40); do
        screen=$(tmux -L wtf capture-pane -p)
        ! grep -qF -e "$text" -e EXITED <<< "$screen" || break
        sleep 0.5
    done
    tmux -L wtf kill-server
    grep -qF "$text" <<< "$screen" && ! grep -qF EXITED <<< "$screen" && return
    # The default dashboard shows the machine's IP address and location, which
    # do not belong in a public log
    grep -viE '[0-9a-f]+[.:][0-9a-f]+[.:]|City|Region|Country|Loc |Org |Hostname' <<< "$screen" || true
    return 1
}

echo "== The version"
version=$(rpm -q --qf '%{version}' wtf)
wtfutil --version | grep -Fx "WTF $version" || fail "wtfutil does not report version $version"

echo "== A dashboard"
cat > "$WORKDIR/config.yml" <<'EOF'
wtf:
  grid:
    columns: [50, 50]
    rows: [10, 10]
  refreshInterval: 1
  mods:
    command:
      type: cmdrunner
      cmd: "echo"
      args: ["hello from cmdrunner"]
      enabled: true
      position: {top: 0, left: 0, height: 1, width: 1}
      refreshInterval: 30
    clocks:
      title: "Clocks"
      enabled: true
      locations:
        Vancouver: "America/Vancouver"
      position: {top: 0, left: 1, height: 1, width: 1}
      refreshInterval: 15
EOF
shows "hello from cmdrunner" "--config=$WORKDIR/config.yml" || fail "no output from the cmdrunner module"
shows "Vancouver" "--config=$WORKDIR/config.yml" || fail "no output from the clocks module"

echo "== The first run"
# wtfutil takes the home directory from $HOME in some places and from the user
# database in others, and fails where they differ, as in a GitHub Actions
# container, whose $HOME is /github/home
HOME=$(getent passwd "$(id -u)" | cut -d: -f6)
export HOME
rm -rf ~/.config/wtf
shows "Clocks" || fail "the default dashboard does not show its clocks"
[ -s ~/.config/wtf/config.yml ] || fail "the first run did not write a config"

exit "$status"
