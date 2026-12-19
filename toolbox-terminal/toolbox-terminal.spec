# Runs interactive bash terminals inside a toolbox container, with the host's
# prompt. Nothing is compiled.

Name:           toolbox-terminal
Version:        1
Release:        7%{?dist}
Summary:        Open terminals inside a toolbox container

License:        MIT

Source0:        toolbox-terminal.sh
Source1:        toolbox-terminal-setup
Source2:        prompt.sh
Source3:        podman

BuildArch:      noarch

BuildRequires:  bash

Requires:       bash
Requires:       podman
Requires:       toolbox

%description
Makes a user's terminals start inside a toolbox container, with the prompt
the host shows: the host's name and colours, without the container's mark.
The container is fedora-toolbox, created on first use from the latest stable
Fedora, or the one named by TOOLBOX_CONTAINER.

Terminals start bash on the host, which enters the container. Ptyxis, which
has its own support for containers, is left alone. Shells of root, over SSH,
without a terminal or with NO_TOOLBOX=1 set stay on the host, as does a
terminal whose container cannot start. In the container, host-shell opens a
shell on the host. toolbox-terminal-setup sets up another container.

podman in the container is a client of the host's, through the user's
podman.socket, so that podman-compose, installed in the container, works
there. toolbox-terminal-setup enables the socket and installs podman-remote in
the container.

%prep

%build

%install
install -D -p -m 0644 %{SOURCE0} %{buildroot}%{_sysconfdir}/profile.d/toolbox-terminal.sh
install -D -p -m 0755 %{SOURCE1} %{buildroot}%{_bindir}/toolbox-terminal-setup
install -D -p -m 0644 %{SOURCE2} %{buildroot}%{_datadir}/toolbox-terminal/prompt.sh
install -D -p -m 0755 %{SOURCE3} %{buildroot}%{_datadir}/toolbox-terminal/bin/podman

%check
bash -n %{buildroot}%{_sysconfdir}/profile.d/toolbox-terminal.sh
bash -n %{buildroot}%{_bindir}/toolbox-terminal-setup
bash -n %{buildroot}%{_datadir}/toolbox-terminal/prompt.sh
sh -n %{buildroot}%{_datadir}/toolbox-terminal/bin/podman

%files
%config(noreplace) %{_sysconfdir}/profile.d/toolbox-terminal.sh
%{_bindir}/toolbox-terminal-setup
%{_datadir}/toolbox-terminal/

%changelog
* Sat Dec 19 2026 Martin Rixham <martin.rixham@gmail.com> - 1-7
- Reach the host's podman through its socket, with podman-remote, so that it
  sees the container's environment; run toolbox-terminal-setup again for
  containers already set up

* Sat Dec 19 2026 Martin Rixham <martin.rixham@gmail.com> - 1-6
- Create the container, now fedora-toolbox, from the latest stable Fedora
  instead of toolbox's default image

* Wed Dec 16 2026 Martin Rixham <martin.rixham@gmail.com> - 1-5
- Leave Ptyxis alone: neither set its profile nor enter the container in it

* Tue Dec 15 2026 Martin Rixham <martin.rixham@gmail.com> - 1-4
- Run the host's podman in the container, for podman-compose

* Tue Dec 15 2026 Martin Rixham <martin.rixham@gmail.com> - 1-3
- In Ptyxis, enter the container as soon as it has been set up

* Wed Dec 09 2026 Martin Rixham <martin.rixham@gmail.com> - 1-2
- In Ptyxis, set up again when the container has been removed

* Wed Dec 09 2026 Martin Rixham <martin.rixham@gmail.com> - 1-1
- Initial package
