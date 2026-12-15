# Runs interactive bash terminals inside a toolbox container, with the host's
# prompt. Nothing is compiled.

Name:           toolbox-terminal
Version:        1
Release:        4%{?dist}
Summary:        Open every terminal inside a toolbox container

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
# gsettings, to set Ptyxis's profile
Requires:       glib2

%description
Makes a user's terminals start inside a toolbox container, with the prompt
the host shows: the host's name and colours, without the container's mark.
The container is toolbox's default, created on first use, or the one named
by TOOLBOX_CONTAINER.

Ptyxis is set to open new tabs in the container, and "My Computer" in its
menu still opens a shell on the host. Other terminals start bash on the
host, which enters the container. Shells of root, over SSH, without a
terminal or with NO_TOOLBOX=1 set stay on the host, as does a terminal whose
container cannot start. In the container, host-shell opens a shell on the
host. toolbox-terminal-setup sets up another container.

podman in the container runs the host's, so that podman-compose, installed in
the container, works there.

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
* Tue Dec 15 2026 Martin Rixham <martin.rixham@gmail.com> - 1-4
- Run the host's podman in the container, for podman-compose

* Tue Dec 15 2026 Martin Rixham <martin.rixham@gmail.com> - 1-3
- In Ptyxis, enter the container as soon as it has been set up

* Wed Dec 09 2026 Martin Rixham <martin.rixham@gmail.com> - 1-2
- In Ptyxis, set up again when the container has been removed

* Wed Dec 09 2026 Martin Rixham <martin.rixham@gmail.com> - 1-1
- Initial package
