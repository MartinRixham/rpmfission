# shellcheck shell=bash
# toolbox-terminal: starts interactive bash terminals inside a toolbox
# container. Runs on the host only: toolbox containers have their own /etc.
#
# - In Ptyxis, the default profile opens tabs in the container itself, and
#   "My Computer" opens them here, on the host, so this shell is left alone.
#   The first time, and again if the container has been removed,
#   toolbox-terminal-setup sets that up, and this shell, opened before it
#   was, is replaced as in other terminals.
# - In other terminals, the shell is replaced by "toolbox enter", running
#   toolbox-terminal-setup first for a container it has not set up.
#
# Set in the environment, such as in ~/.config/environment.d/*.conf:
#   TOOLBOX_CONTAINER=<name>   the container (default: toolbox's own)
#   NO_TOOLBOX=1               stay on the host
# "NO_TOOLBOX=1 bash" opens one host shell; so does "host-shell" in the
# container.

[ -n "${BASH_VERSION:-}" ] || return 0
case $- in *i*) ;; *) return 0 ;; esac

# Not in any container, not for root (sudo -i), SSH or Claude Code, and only
# on a real terminal with toolbox installed
if [ -z "${NO_TOOLBOX:-}" ] && ! [ -e /run/.containerenv ] && [ -z "${container:-}" ] \
   && [ "${EUID:-0}" -ne 0 ] && [ -z "${SSH_CONNECTION:-}" ] && [ -z "${CLAUDECODE:-}" ] \
   && [ -t 0 ] && [ -t 1 ] && [ "${TERM:-dumb}" != dumb ] \
   && command -v toolbox > /dev/null && command -v toolbox-terminal-setup > /dev/null; then

    __toolbox_terminal() {
        local state=${XDG_STATE_HOME:-$HOME/.local/state}/toolbox-terminal
        local name=${TOOLBOX_CONTAINER:-$(. /etc/os-release && echo "$ID-toolbox-$VERSION_ID")}
        local id

        if [ -n "${PTYXIS_VERSION:-}" ]; then
            # Again only when the container it set Ptyxis to has gone, so
            # that choosing the host again in Ptyxis's profile sticks
            id=$(cat "$state/ptyxis" 2> /dev/null)
            if [ -n "$id" ] && podman container exists "$id" 2> /dev/null; then
                return 0
            fi
            toolbox-terminal-setup "$name" || {
                echo "toolbox-terminal: could not set up $name, staying on the host" >&2
                return 1
            }
        else
            id=$(podman container inspect --format '{{.Id}}' "$name" 2> /dev/null)
            if [ -z "$id" ] || ! [ -e "$state/$id" ]; then
                toolbox-terminal-setup --no-ptyxis "$name" || {
                    echo "toolbox-terminal: could not set up $name, staying on the host" >&2
                    return 1
                }
            fi
        fi
        # Replace this shell only if the container starts; otherwise stay
        toolbox run --container "$name" true 2> /dev/null || {
            echo "toolbox-terminal: could not start $name, staying on the host" >&2
            return 1
        }
        exec toolbox enter "$name"
    }
    __toolbox_terminal
    unset -f __toolbox_terminal
fi
