#!/bin/bash
# Runs zellij in the Toolbx container zellij-toolbox, creating it with
# "toolbox create" from the latest fedora-toolbox image the first time, so that
# "toolbox enter zellij-toolbox" works too. Arguments are zellij's.
#
# Both the zellij-toolbox package and the Flatpak (see flatpak/) run this on the
# host, and share the container, so it must not depend on either being there:
# zellij is installed in the container, and the config copied to it.
#
# Toolbx shares the user's home, /tmp, $XDG_RUNTIME_DIR and the rest of what it
# shares, and the host's files are at /run/host. The container has the host's
# prompt from there, or else the copy of Fedora's that the Flatpak passes.
#
# podman in it is podman-remote, a client of the host's through the user's
# podman.socket, which CONTAINER_HOST names, also in "toolbox enter". The
# connection "local" is the same socket, for what only looks at podman's
# connections, such as podman-tui.
#
# systemctl, journalctl and the like in it are clients of the host's systemd,
# through the sockets Toolbx shares. The image does not have them. They work as
# the user, not with sudo: the container's root is not the host's, so polkit asks
# for the password instead.
#
# flatpak in it runs the host's, through flatpak-spawn, which the image has.
#
# To start over with a new container: podman rm -f zellij-toolbox
set -euo pipefail

name=zellij-toolbox
image=registry.fedoraproject.org/fedora-toolbox:latest

# Rootless podman is the user's: root, and shells already in a container, run
# zellij where they are
if [ "$EUID" -eq 0 ] || [ -e /run/.containerenv ]; then
    if [ ! -x /usr/bin/zellij ]; then
        echo "zellij-toolbox: root, and shells in a container, need the zellij" \
            "package installed where they are: dnf install zellij" >&2
        exit 1
    fi
    exec /usr/bin/zellij "$@"
fi

if ! command -v toolbox > /dev/null; then
    echo "zellij-toolbox: needs toolbox on the host" >&2
    exit 1
fi

runtime=${XDG_RUNTIME_DIR:-/run/user/$EUID}
socket=$runtime/podman/podman.sock
user=$(id -un)
terminfo=/etc/terminfo:/usr/share/terminfo:/run/host/usr/share/terminfo

# The system-wide config: the host's, or else the one the Flatpak passes
config=${TOOLBOX_CONFIG:-}
if [ -r /etc/zellij/config.kdl ]; then
    config=$(< /etc/zellij/config.kdl)
fi

# Run as root in the new container, with podman's socket as $1. Toolbx has
# already given the user sudo, and linked the host's resolv.conf.
# shellcheck disable=SC2016
setup='
set -eu
# The prompt of the host. bash skips the link if the host does not have it, and
# the Flatpak replaces it (see below)
ln -sfn /run/host/etc/profile.d/bash-color-prompt.sh /etc/profile.d/bash-color-prompt.sh
# The repository zellij comes from
dnf config-manager addrepo --from-repofile=https://martinrixham.github.io/rpmfission/rpmfission.repo
dnf -y install podman-remote zellij
# Clients of the host'"'"'s systemd, and polkit for pkttyagent, which asks for the
# password. The weak dependencies are services, such as systemd-resolved.
dnf -y --setopt=install_weak_deps=False install systemd polkit
ln -sfn /usr/bin/podman-remote /usr/local/bin/podman
# Not with "podman system connection add", which writes to the shared home
mkdir -p /etc/containers/containers.conf.d
cat > /etc/containers/containers.conf.d/zellij-toolbox.conf <<EOF
[engine]
active_service = "local"

[engine.service_destinations.local]
uri = "unix://$1"
EOF
'

# Run as root in the container at each start, with the config as $1, the
# prompt the Flatpak passes, if any, as $2, and podman's socket as $3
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
# Containers from before 1.0-3 may not have these. zellij starts without them.
if [ ! -x /usr/bin/systemctl ] || [ ! -x /usr/bin/pkttyagent ]; then
    echo "Installing systemctl in the container..."
    dnf -y --setopt=install_weak_deps=False install systemd polkit ||
        echo "zellij-toolbox: could not install systemctl in the container" >&2
fi
# The host'"'"'s flatpak, unless the container has its own
flatpak=/usr/local/bin/flatpak
if [ ! -e "$flatpak" ] && [ ! -L "$flatpak" ]; then
    cat > "$flatpak" <<\EOF
#!/bin/sh
# From zellij-toolbox: runs the flatpak of the host
[ ! -x /usr/bin/flatpak ] || exec /usr/bin/flatpak "$@"
# flatpak-spawn fails in a directory the host does not have
[ -d "/run/host$PWD" ] || cd
exec flatpak-spawn --host flatpak "$@"
EOF
    chmod 755 "$flatpak"
fi
# -e fails for a link to a prompt the host does not have. It is removed first, as
# writing to it would write to the host.
prompt=/etc/profile.d/bash-color-prompt.sh
if [ -n "$2" ] && [ ! -e "$prompt" ]; then
    rm -f "$prompt"
    printf "%s\n" "$2" > "$prompt"
fi
# For shells that zellij-toolbox does not start, such as "toolbox enter". In a
# Toolbx container, toolbox.sh from the host sets a prompt of its own, after
# bash-color-prompt.sh, which sorts before it. This sorts after it, and has
# bash-color-prompt set its prompt again, or else leaves bash'"'"'s default. Both
# Toolbx'"'"'s prompt and, if $container is set, bash-color-prompt'"'"'s start with
# a ⬢, which neither does here. The host in the prompt is fedora, as Toolbx names
# every container toolbx; only the prompt is changed, not the hostname.
{
    printf "export CONTAINER_HOST=\"unix://%s\"\n" "$3"
    printf "export TERMINFO_DIRS=%s\n" "'"$terminfo"'"
    cat <<\EOF
if [ -n "${BASH_VERSION:-}" ]; then
    case "${PS1:-}" in
        *⬢*) PS1="[\u@\h \W]\\$ " ;;
    esac
    if [ "$(type -t prompt_default_setup_checked)" = function ]; then
        container= prompt_default_setup_checked
    fi
    [ -z "${PS1:-}" ] || PS1=${PS1//\\h/fedora}
    [ -z "${PROMPT_USERHOST:-}" ] || PROMPT_USERHOST=${PROMPT_USERHOST//\\h/fedora}
fi
EOF
} > /etc/profile.d/zellij-toolbox.sh
[ -n "$1" ] || exit 0
mkdir -p /etc/zellij
printf "%s\n" "$1" > /etc/zellij/config.kdl
'

# Creates the container under another name until it is set up, so that an
# interrupted setup is started over. "toolbox create" pulls only a missing
# image, so the latest is pulled first.
create() {
    local new=$name-setup
    echo "Creating the container $name..."
    podman rm -f --ignore "$new" > /dev/null
    podman pull --quiet "$image" > /dev/null &&
        toolbox --assumeyes create --image "$image" "$new" > /dev/null &&
        toolbox run --container "$new" sudo sh -c "$setup" sh "$socket" &&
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
    # "toolbox run" starts the container and waits for Toolbx to set it up.
    # Containers from before 0.46.1-7 were made by podman create, not Toolbx.
    if [ "$(podman inspect --format '{{.Path}}' "$name" 9>&-)" = toolbox ]; then
        toolbox run --container "$name" \
            sudo sh -c "$update" sh "$config" "${TOOLBOX_PROMPT:-}" "$socket" 9>&-
    else
        echo "zellij-toolbox: \"toolbox enter\" cannot use the older container" \
            "$name. To replace it, losing what was installed in it:" \
            "podman rm -f $name" >&2
        podman start "$name" 9>&- > /dev/null &&
            podman exec --user root "$name" \
                sh -c "$update" sh "$config" "${TOOLBOX_PROMPT:-}" "$socket" 9>&-
    fi || echo "zellij-toolbox: could not update the config in the container" >&2
) 9> "$runtime/$name.lock"

# Of the terminal and the desktop session; unset ones are left out
env=()
for var in TERM COLORTERM NO_COLOR LANG "${!LC_@}" "${!ZELLIJ@}" \
    DISPLAY WAYLAND_DISPLAY XAUTHORITY DBUS_SESSION_BUS_ADDRESS SSH_AUTH_SOCK \
    DESKTOP_SESSION XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE; do
    [ -z "${!var+set}" ] || env+=(--env "$var=${!var}")
done
# podman sets container=oci, which makes the prompt start with a ⬢
env+=(--env CONTAINER_HOST="unix://$socket" --env TERMINFO_DIRS="$terminfo"
    --env HOME="$HOME" --env USER="$user" --env SHELL=/bin/bash
    --env XDG_RUNTIME_DIR="$runtime" --env container=)

tty=()
if [ -t 0 ] && [ -t 1 ]; then
    tty=(--tty)
fi

# As the user, in the current directory, or the host's one at /run/host if the
# container does not have it. No detach keys: podman's would hold back Ctrl p.
# shellcheck disable=SC2016
exec podman exec --user "$user" --interactive "${tty[@]}" --detach-keys= \
    "${env[@]}" "$name" sh -c '
    cd "$1" 2> /dev/null || cd "/run/host$1" 2> /dev/null || cd
    shift
    zellij --version > /dev/null || {
        echo "zellij does not run in this container." >&2
        echo "To replace it, losing what was installed in it: podman rm -f '"$name"'" >&2
        exit 1
    }
    exec zellij "$@"' sh "$PWD" "$@"
