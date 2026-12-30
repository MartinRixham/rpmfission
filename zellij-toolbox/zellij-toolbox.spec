# The launcher, desktop entry and system-wide config for running zellij in a
# Toolbx container. zellij itself is the zellij package, which the launcher
# installs in the container. Nothing is compiled. The Flatpak in flatpak/ is
# made from the same files.

Name:           zellij-toolbox
# Its own, not zellij's. It was a subpackage of zellij up to 0.46.1-9.
Version:        1.0
Release:        4%{?dist}
Summary:        Zellij in a Toolbx container, with a desktop entry

License:        MIT
URL:            https://zellij.dev

# Installed as /usr/bin/zellij-toolbox
Source0:        zellij-toolbox.sh
# Launches zellij-toolbox in foot
Source1:        zellij.desktop
# System-wide config, for users who have no config of their own
Source2:        zellij-config.kdl
# For GNOME Software and other software centres
Source3:        dev.zellij.Zellij.metainfo.xml
# Upstream's assets/logo.svg, of 0.46.1. It is taller than wide and has no
# viewBox, so icon renderers that scale it to a square squash the hexagon. The
# canvas is made square here, with the hexagon centred.
Source4:        zellij.svg
# Upstream's, for the logo
Source5:        LICENSE.md

BuildArch:      noarch

BuildRequires:  appstream
BuildRequires:  desktop-file-utils

# Used by zellij-toolbox.sh
Requires:       bash
Requires:       podman
Requires:       toolbox
Requires:       util-linux-core

# Used by the desktop entry
Requires:       foot
Requires:       droid-sans-mono-nerd-fonts

%description
Runs zellij in a Toolbx container, zellij-toolbox, created on first use from
the latest fedora-toolbox image, which toolbox enter can also use, with the
host's prompt. podman and systemctl in the container are clients of the host's,
and flatpak runs the host's.

Also has a desktop entry that starts it, and zellij's system-wide config.

%prep
%setup -q -c -T
cp -p %{SOURCE5} .

%build

%install
install -Dpm 0755 %{SOURCE0} %{buildroot}%{_bindir}/zellij-toolbox
desktop-file-install --dir=%{buildroot}%{_datadir}/applications %{SOURCE1}
install -Dpm 0644 %{SOURCE2} %{buildroot}%{_sysconfdir}/zellij/config.kdl
install -Dpm 0644 %{SOURCE3} \
    %{buildroot}%{_metainfodir}/dev.zellij.Zellij.metainfo.xml
install -Dpm 0644 %{SOURCE4} \
    %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/zellij.svg

%check
desktop-file-validate %{buildroot}%{_datadir}/applications/zellij.desktop
appstreamcli validate --no-net %{buildroot}%{_metainfodir}/dev.zellij.Zellij.metainfo.xml
bash -n %{buildroot}%{_bindir}/zellij-toolbox

%files
%license LICENSE.md
%{_bindir}/zellij-toolbox
%{_datadir}/applications/zellij.desktop
%{_datadir}/icons/hicolor/scalable/apps/zellij.svg
%{_metainfodir}/dev.zellij.Zellij.metainfo.xml
%dir %{_sysconfdir}/zellij
%config(noreplace) %{_sysconfdir}/zellij/config.kdl

%changelog
* Wed Dec 30 2026 Martin Rixham <martin.rixham@gmail.com> - 1.0-4
- Have flatpak in the container run the host's

* Mon Dec 28 2026 Martin Rixham <martin.rixham@gmail.com> - 1.0-3
- Install systemctl and journalctl in the container, for the host's systemd

* Wed Dec 23 2026 Martin Rixham <martin.rixham@gmail.com> - 1.0-2
- Have fedora as the host in the container's prompt, rather than toolbx

* Wed Dec 23 2026 Martin Rixham <martin.rixham@gmail.com> - 1.0-1
- Split out of zellij, whose changelog has the changes up to 0.46.1-9, with a
  version of its own
- Say so when run by root, or in a container, without zellij installed there
