# shellcheck shell=bash
# toolbox-terminal: linked into a toolbox container's /etc/profile.d by
# toolbox-terminal-setup, from the host's /usr/share/toolbox-terminal
# through /run/host. Sets the prompt the host shows: the host's name and
# colours, without the container's ⬢. Read after toolbox.sh, bash-color-prompt.sh
# and vte.sh, which set the prompt first. Also makes podman a client
# of the host's.

[ -f /run/.toolboxenv ] || [ -f /run/.toolbxenv ] || return 0

# The podman there is a client of the host's: see the comment in it
case ":$PATH:" in
    *:/run/host/usr/share/toolbox-terminal/bin:*) ;;
    *) PATH=/run/host/usr/share/toolbox-terminal/bin:$PATH ;;
esac
# For the container's own podman, if run by its path, and for podman's libraries
export CONTAINER_HOST="${CONTAINER_HOST:-unix://${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/podman/podman.sock}"

[ -n "${BASH_VERSION:-}" ] || return 0
case $- in *i*) ;; *) return 0 ;; esac

__toolbox_terminal_prompt() {
    # The container has a hostname of its own; setup records the host's
    local host
    host=$(cat /etc/toolbox-terminal-host 2> /dev/null)
    host=${host:-fedora}
    host=${host%%.*}

    if [ -f /run/host/etc/profile.d/bash-color-prompt.sh ]; then
        # The host's own prompt script, as if out of a container, from the
        # default prompt it starts from on the host, with the host's name
        # for \h
        local container=
        PS1="[\u@\h \W]\\$ "
        . /run/host/etc/profile.d/bash-color-prompt.sh
        if declare -F prompt_default_setup_checked > /dev/null; then
            PS1="[\u@\h \W]\\$ "
            PROMPT_USERHOST="\\u@$host"
            prompt_default_setup_checked
            unset PROMPT_CONTAINER
        fi
    else
        PS1="[\\u@$host \\W]\\$ "
    fi

    # vte.sh marked the prompt for the terminal before it was replaced
    if [ "${VTE_VERSION:-0}" -ge 3405 ] && [[ "$PS1" != *\]133\;* ]]; then
        PS1='\[\e]133;D;$?\e\\\e]133;A\e\\\]'"$PS1"'\[\e]133;B\e\\\]'
    fi
}
__toolbox_terminal_prompt
unset -f __toolbox_terminal_prompt

alias host-shell='flatpak-spawn --host --env=NO_TOOLBOX=1 bash -l'
