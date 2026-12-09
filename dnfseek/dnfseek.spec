# Upstream has no releases or tags, so this is a snapshot of a commit.
# update/check-updates.sh skips it; bump the commit and date by hand.
%global commit      d8c9ba72e293e7c86d6b687e78d1c88d787130d0
%global shortcommit %(c=%{commit}; echo ${c:0:7})
%global date        20251025

Name:           dnfseek
Version:        0^%{date}git%{shortcommit}
Release:        1%{?dist}
Summary:        Terminal package browser for dnf, built on fzf

License:        MIT
URL:            https://github.com/OmarHesham2356/dnfseek
Source0:        %{url}/archive/%{commit}/%{name}-%{shortcommit}.tar.gz
# Fixes for dnf5: its lists have a single heading line, so upstream dropped
# the first installed and first available package; and its installed check
# never matched a name.arch, so installed packages were offered Install
# rather than Remove and Update. Also lets dnf ask before it installs or
# removes anything (upstream passes -y, which also accepts a new
# repository's signing key unseen), and refreshes the installed list after.
Patch0:         dnfseek-dnf5-fixes.patch

BuildArch:      noarch

Requires:       dnf5
Requires:       fzf
Requires:       rpm
Requires:       sudo

%description
dnfseek is a terminal user interface for browsing packages with dnf, in the
manner of pacseek on Arch Linux. It lists installed and available packages
in fzf with a live preview of dnf info, and installs, reinstalls, removes or
updates the selected package, or shows its dependencies.

%prep
%autosetup -n %{name}-%{commit} -p1

%build
# A shell script; nothing to build

%install
install -Dpm 0755 dnfseek %{buildroot}%{_bindir}/dnfseek

%check
bash -n %{buildroot}%{_bindir}/dnfseek

%files
%license LICENSE
%doc README.md
%{_bindir}/dnfseek

%changelog
* Wed Dec 09 2026 Martin Rixham <martin.rixham@gmail.com> - 0^20251025gitd8c9ba7-1
- Initial package
- Fix the package lists and installed check for dnf5
- Let dnf confirm before installing or removing
