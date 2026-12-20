#!/bin/bash
# Runs zellij in the podman container zellij-toolbox, creating it from the
# latest fedora-toolbox image the first time. Arguments are zellij's.
#
# Both the zellij-toolbox package and the Flatpak (see flatpak/) run this on the
# host, and share the container, so it must not depend on either being there:
# zellij is installed in the container, and the config copied to it.
#
# The container sees the host's files at /run/host, and has the host's prompt
# from there, or else the copy of Fedora's that the Flatpak passes. The user's home, /tmp and $XDG_RUNTIME_DIR are shared.
#
# podman in it is podman-remote, a client of the host's through the user's
# podman.socket, which CONTAINER_HOST names. The connection "local" is the same
# socket, for what only looks at podman's connections, such as podman-tui.
#
# To start over with a new container: podman rm -f zellij-toolbox
set -euo pipefail

name=zellij-toolbox
image=registry.fedoraproject.org/fedora-toolbox:latest

# Rootless podman is the user's: root, and shells already in a container, run
# zellij where they are
if [ "$EUID" -eq 0 ] || [ -e /run/.containerenv ]; then
    exec /usr/bin/zellij "$@"
fi

runtime=${XDG_RUNTIME_DIR:-/run/user/$EUID}
user=$(id -un)

# The system-wide config: the host's, or else the one the Flatpak passes
config=${TOOLBOX_CONFIG:-}
if [ -r /etc/zellij/config.kdl ]; then
    config=$(< /etc/zellij/config.kdl)
fi

# Run as root in the new container, with the user's name as $1 and podman's
# socket as $2
# shellcheck disable=SC2016
setup='
set -eu
# As the host resolves names, also after it changes network
ln -sfn /run/host/etc/resolv.conf /etc/resolv.conf
# The prompt of the host. bash skips the link if the host does not have it, and
# the Flatpak replaces it (see below)
ln -sfn /run/host/etc/profile.d/bash-color-prompt.sh /etc/profile.d/bash-color-prompt.sh
printf "%s ALL=(ALL) NOPASSWD: ALL\n" "$1" > /etc/sudoers.d/zellij-toolbox
chmod 0440 /etc/sudoers.d/zellij-toolbox
# The repository zellij comes from
dnf config-manager addrepo --from-repofile=https://martinrixham.github.io/rpmfission/rpmfission.repo
dnf -y install podman-remote zellij
ln -sfn /usr/bin/podman-remote /usr/local/bin/podman
# Not with "podman system connection add", which writes to the shared home
mkdir -p /etc/containers/containers.conf.d
cat > /etc/containers/containers.conf.d/zellij-toolbox.conf <<EOF
[engine]
active_service = "local"

[engine.service_destinations.local]
uri = "unix://$2"
EOF
'

# Run as root in the container at each start, with the config as $1 and
# the prompt the Flatpak passes, if any, as $2
# shellcheck disable=SC2016
update='
set -eu
# Containers from before 0.46.1-5 have links to zellij and its config on the
# host, where the Flatpak has neither
if [ -L /usr/local/bin/zellij ]; then
    echo "Installing zellij in the container..."
    dnf -y install zellij
    rm -f /usr/local/bin/zellij
fi
[ ! -L /etc/zellij ] || rm -f /etc/zellij
# -e fails for a link to a prompt the host does not have. It is removed first, as
# writing to it would write to the host.
prompt=/etc/profile.d/bash-color-prompt.sh
if [ -n "$2" ] && [ ! -e "$prompt" ]; then
    rm -f "$prompt"
    printf "%s\n" "$2" > "$prompt"
fi
[ -n "$1" ] || exit 0
mkdir -p /etc/zellij
printf "%s\n" "$1" > /etc/zellij/config.kdl
'

# Creates the container under another name until it is set up, so that an
# interrupted setup is started over
create() {
    local new=$name-setup socket=$runtime/podman/podman.sock home
    home=$(realpath "$HOME")
    local volumes=(
        --volume /:/run/host:rslave
        --volume /tmp:/tmp:rslave
        --volume "$runtime:$runtime:rslave"
        --volume "$home:$HOME:rslave"
    )
    # /home is a link to /var/home on Silverblue
    [ "$home" = "$HOME" ] || volumes+=(--volume "$home:$home:rslave")

    echo "Creating the container $name..."
    podman rm -f --ignore "$new" > /dev/null
    # podman sets container=oci, which makes the prompt start with a ⬢
    podman create --name "$new" --pull newer --init \
        --userns keep-id --passwd-entry "$user:*:$EUID:$(id -g)::$HOME:/bin/bash" \
        --uts host --network host --dns none --tz local \
        --pids-limit -1 --ulimit host --security-opt label=disable \
        "${volumes[@]}" --workdir "$HOME" \
        --env HOME="$HOME" --env USER="$user" --env SHELL=/bin/bash \
        --env XDG_RUNTIME_DIR="$runtime" \
        --env CONTAINER_HOST="unix://$socket" \
        --env TERMINFO_DIRS=/etc/terminfo:/usr/share/terminfo:/run/host/usr/share/terminfo \
        --env container= \
        "$image" sleep infinity > /dev/null &&
        podman start "$new" > /dev/null &&
        podman exec --user root "$new" sh -c "$setup" sh "$user" "$socket" &&
        systemctl --user enable --now podman.socket &&
        podman rename "$new" "$name"
}

# One at a time, if several terminals are opened at once. podman must not
# inherit the lock, as the container would keep it.
(
    flock 9
    if ! podman container exists "$name" 9>&-; then
        create 9>&- || {
            echo "zellij-toolbox: could not set up the container $name" >&2
            exit 1
        }
    fi
    podman start "$name" 9>&- > /dev/null
    podman exec --user root "$name" sh -c "$update" sh "$config" "${TOOLBOX_PROMPT:-}" 9>&- ||
        echo "zellij-toolbox: could not update the config in the container" >&2
) 9> "$runtime/$name.lock"

# Of the terminal and the desktop session; unset ones are left out
env=()
for var in TERM COLORTERM NO_COLOR LANG "${!LC_@}" "${!ZELLIJ@}" \
    DISPLAY WAYLAND_DISPLAY XAUTHORITY DBUS_SESSION_BUS_ADDRESS SSH_AUTH_SOCK \
    DESKTOP_SESSION XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE; do
    [ -z "${!var+set}" ] || env+=(--env "$var=${!var}")
done

tty=()
if [ -t 0 ] && [ -t 1 ]; then
    tty=(--tty)
fi

# In the current directory, or the host's one at /run/host if the container
# does not have it. No detach keys: podman's would hold back Ctrl p.
# shellcheck disable=SC2016
exec podman exec --interactive "${tty[@]}" --detach-keys= "${env[@]}" "$name" sh -c '
    cd "$1" 2> /dev/null || cd "/run/host$1" 2> /dev/null || cd
    shift
    zellij --version > /dev/null || {
        echo "zellij does not run in this container." >&2
        echo "To replace it, losing what was installed in it: podman rm -f '"$name"'" >&2
        exit 1
    }
    exec zellij "$@"' sh "$PWD" "$@"
