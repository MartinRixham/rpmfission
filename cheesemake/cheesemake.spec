# The script looks for its plugins (*.chevre) in its own directory, after
# following symlinks, so both are in %%{_datadir}/cheesemake and the command,
# cmk, is a symlink to the script, as upstream's README installs it.

Name:           cheesemake
Version:        1.1.0
Release:        1%{?dist}
Summary:        Declarative build tool for C and C++

License:        GPL-3.0-only
URL:            https://github.com/martinrixham/cheesemake
Source0:        %{url}/archive/v%{version}/%{name}-%{version}.tar.gz

BuildArch:      noarch

# For the tests: what cheesemake needs, then what the examples need
BuildRequires:  binutils
BuildRequires:  diffutils
BuildRequires:  gcc
BuildRequires:  jq
BuildRequires:  openssl
BuildRequires:  pkgconf-pkg-config
BuildRequires:  procps-ng
BuildRequires:  shunit2
BuildRequires:  check-devel
BuildRequires:  clang
BuildRequires:  clang-tools-extra
BuildRequires:  compiler-rt
BuildRequires:  cppcheck
BuildRequires:  gcovr
BuildRequires:  glib2-devel
BuildRequires:  libasan
BuildRequires:  libtsan
BuildRequires:  libubsan
BuildRequires:  valgrind

# nm and ar
Requires:       binutils
Requires:       coreutils
Requires:       diffutils
Requires:       findutils
Requires:       grep
Requires:       jq
Requires:       openssl
Requires:       pkgconf-pkg-config
# pgrep
Requires:       procps-ng
Requires:       sed
# The recipe names the compiler
Recommends:     gcc
# For the plugins, where a recipe uses them: clang-tidy, msan (clang and
# compiler-rt), sanitize (libasan and libubsan), tsan (libtsan) and those of
# the packages' names
Suggests:       clang
Suggests:       clang-tools-extra
Suggests:       compiler-rt
Suggests:       cppcheck
Suggests:       gcovr
Suggests:       libasan
Suggests:       libtsan
Suggests:       libubsan
Suggests:       valgrind

%description
Cheesemake is a declarative build tool for C and C++, written in Bash. A
recipe.json file describes the project, and cmk validates, compiles, tests,
packages, verifies and runs it. It has plugins for static and dynamic analysis
tools such as cppcheck and valgrind, and runs a project's own plugins.

%prep
%autosetup -n Cheesemake-%{version}

%build
# A shell script; nothing to build

%install
install -Dpm 0755 cheesemake %{buildroot}%{_datadir}/%{name}/cheesemake
install -pm 0644 *.chevre %{buildroot}%{_datadir}/%{name}/
install -d %{buildroot}%{_bindir}
ln -s ../share/%{name}/cheesemake %{buildroot}%{_bindir}/cmk

%check
./test/run_tests.sh
# The installed command, with a plugin from its own directory
cp -R example/plugins installed-check
(cd installed-check && %{buildroot}%{_bindir}/cmk validate)
%{buildroot}%{_bindir}/cmk | grep -F 'usage: cmk '

%files
%license LICENSE
%doc README.md example
%{_bindir}/cmk
%{_datadir}/%{name}/

%changelog
* Wed Dec 23 2026 Martin Rixham <martin.rixham@gmail.com> - 1.1.0-1
- Update to 1.1.0

* Wed Dec 23 2026 Martin Rixham <martin.rixham@gmail.com> - 1.0.0-1
- Initial package
