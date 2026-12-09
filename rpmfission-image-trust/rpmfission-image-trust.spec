# Makes podman, skopeo and rpm-ostree accept this repository's Silverblue
# image (silverblue/) only when it is signed by the repository's key, the one
# dnf checks the packages with, so that
#
#   rpm-ostree rebase ostree-image-signed:docker://<image>:<release>
#
# verifies it. ghcr.io cannot store GPG signatures, so build-image.yml
# publishes them beside the repository, under sigstore/ (see
# .github/scripts/sign-image.sh), where the registries.d file points. The
# image holds this package too, so upgrades keep verifying after the rebase.
#
# RPM-GPG-KEY-rpmfission is the published key
# (https://martinrixham.github.io/rpmfission/RPM-GPG-KEY-rpmfission); replace
# it if the RPM_SIGNING_KEY secret changes.

%global image ghcr.io/martinrixham/rpmfission-silverblue
%global repo_url https://martinrixham.github.io/rpmfission
%global key %{_sysconfdir}/pki/rpm-gpg/RPM-GPG-KEY-rpmfission

Name:           rpmfission-image-trust
Version:        2
Release:        1%{?dist}
Summary:        Signature policy for the rpmfission Silverblue image

License:        MIT

Source0:        rpmfission-image-trust
Source1:        RPM-GPG-KEY-rpmfission

BuildArch:      noarch

BuildRequires:  python3

# policy.json is containers-common's, and is edited after it is installed
Requires(post): containers-common
Requires(post): python3
Requires(preun): python3

%description
Requires a valid signature by the rpmfission repository's key for the
rpmfission Silverblue image (%{image}), and tells podman,
skopeo and rpm-ostree where the signatures are published, so that the image
can be rebased onto with:

    rpm-ostree rebase ostree-image-signed:docker://%{image}:<release>

It adds the image to /etc/containers/policy.json, keeping the other entries,
and removes it again when uninstalled. rpm-ostree refuses signed images while
the policy's default accepts anything, so the default becomes reject, with
each transport accepting anything in its place, leaving what podman and the
rest accept as it was.

%prep

%build
sed -e 's|@IMAGE@|%{image}|' -e 's|@KEY@|%{key}|' %{SOURCE0} > rpmfission-image-trust
cat > rpmfission.yaml <<EOF
docker:
  %{image}:
    lookaside: %{repo_url}/sigstore
EOF

%install
install -D -p -m 0755 rpmfission-image-trust %{buildroot}%{_libexecdir}/rpmfission-image-trust
install -D -p -m 0644 rpmfission.yaml %{buildroot}%{_sysconfdir}/containers/registries.d/rpmfission.yaml
install -D -p -m 0644 %{SOURCE1} %{buildroot}%{key}

%check
grep -q -- '-----BEGIN PGP PUBLIC KEY BLOCK-----' %{buildroot}%{key}
# Added beside the existing entries, once however often it runs, and removed
# leaving them as they were
export POLICY_JSON=$PWD/policy.json
cat > policy.json <<'EOF'
{"default": [{"type": "insecureAcceptAnything"}],
 "transports": {"docker": {"registry.example": [{"type": "reject"}]}}}
EOF
cp policy.json before.json
%{buildroot}%{_libexecdir}/rpmfission-image-trust add
%{buildroot}%{_libexecdir}/rpmfission-image-trust add
python3 - <<'EOF'
import json
policy = json.load(open("policy.json"))
docker = policy["transports"]["docker"]
assert docker["registry.example"] == [{"type": "reject"}], docker
assert docker["%{image}"] == [{"type": "signedBy", "keyType": "GPGKeys",
                                "keyPath": "%{key}"}], docker
# rpm-ostree's ostree-image-signed refuses an insecure default
assert policy["default"] == [{"type": "reject"}], policy
for t in ("docker", "docker-daemon", "containers-storage", "oci", "dir"):
    assert policy["transports"][t][""] == [{"type": "insecureAcceptAnything"}], policy
EOF
%{buildroot}%{_libexecdir}/rpmfission-image-trust remove
%{buildroot}%{_libexecdir}/rpmfission-image-trust remove
python3 -c 'import json; assert json.load(open("policy.json")) == json.load(open("before.json"))'
test ! -e policy.json.rpmfission-image-trust
# A default that is already strict is left alone, and so on removal
cat > policy.json <<'EOF'
{"default": [{"type": "reject"}]}
EOF
cp policy.json before.json
%{buildroot}%{_libexecdir}/rpmfission-image-trust add
python3 -c 'import json; p = json.load(open("policy.json")); assert p["default"] == [{"type": "reject"}] and list(p["transports"]) == ["docker"], p'
%{buildroot}%{_libexecdir}/rpmfission-image-trust remove
python3 -c 'import json; assert json.load(open("policy.json")) == json.load(open("before.json"))'
rm policy.json
%{buildroot}%{_libexecdir}/rpmfission-image-trust add
python3 -c 'import json; p = json.load(open("policy.json")); assert "%{image}" in p["transports"]["docker"] and p["default"] == [{"type": "reject"}], p'

%post
%{_libexecdir}/rpmfission-image-trust add

# Before the files go, as the helper is one of them
%preun
if [ "$1" -eq 0 ]; then
    %{_libexecdir}/rpmfission-image-trust remove
fi

%files
%{_libexecdir}/rpmfission-image-trust
%{_sysconfdir}/containers/registries.d/rpmfission.yaml
%{key}

%changelog
* Wed Dec 09 2026 Martin Rixham <martin.rixham@gmail.com> - 2-1
- Make the policy's default reject, as rpm-ostree refuses ostree-image-signed
  under an insecureAcceptAnything default

* Mon Dec 07 2026 Martin Rixham <martin.rixham@gmail.com> - 1-1
- Initial package
