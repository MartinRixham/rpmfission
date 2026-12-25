#!/bin/bash
# Tests a built image, run in a container of it as root:
#
#   podman run --rm -v ./silverblue/test.sh:/test.sh:ro,z <image> /test.sh
#
# - ffmpeg is this repository's, with none of Fedora's -free libraries left,
#   and encodes H.264 and H.265.
# - The video drivers can be layered on the image without changing any of
#   its packages, as rpm-ostree install requires. dnf stands in for
#   rpm-ostree, with every installed package locked at its version. This is
#   what holds back an image whose mesa has no matching mesa-freeworld in the
#   repository yet: users who layered video-drivers-amd could not upgrade to
#   it.
# - The image only accepts itself signed by this repository's RPM key
#   (rpmfission-image-trust), so that rpm-ostree upgrade keeps verifying after a rebase.
#
# RUN_REPO, if set, is the URL of a repository whose RPMs are taken ahead of the
# published ones, as in install.sh.
set -euo pipefail

run_repo=()
if [ -n "${RUN_REPO:-}" ]; then
    run_repo=(--repofrompath="rpmfission-run,$RUN_REPO" --setopt=rpmfission-run.priority=1
        --setopt=rpmfission-run.gpgcheck=0 --setopt=rpmfission-run.skip_if_unavailable=False)
fi

status=0
fail() {
    echo "FAIL: $*"
    status=1
}

echo "== ffmpeg"
rpm -q ffmpeg ffmpeg-libs || fail "ffmpeg is not installed"
free=$(rpm -qa 'ffmpeg-free' 'libav*-free' 'libsw*-free' 'libpostproc*-free')
[ -z "$free" ] || fail "Fedora's -free FFmpeg packages are still installed: $(echo $free)"
for encoder in libx264 libx265; do
    ffmpeg -nostdin -hide_banner -loglevel error \
        -f lavfi -i testsrc=size=128x96:rate=10:duration=1 \
        -c:v "$encoder" -pix_fmt yuv420p -f null - ||
        fail "ffmpeg does not encode with $encoder"
done

echo "== Signature policy"
rpm -q rpmfission-image-trust || fail "rpmfission-image-trust is not installed"
python3 - <<'EOF2' || fail "policy.json does not require the image's signature"
import json, glob
policy = json.load(open("/etc/containers/policy.json"))
# rpm-ostree refuses ostree-image-signed under an insecureAcceptAnything default
assert policy["default"] == [{"type": "reject"}], policy["default"]
docker = policy["transports"]["docker"]
ours = [r for r in docker if r.endswith("-silverblue")]
assert len(ours) == 1, ours
[req] = docker[ours[0]]
assert req["type"] == "signedBy" and req["keyType"] == "GPGKeys", req
assert req["keyPath"].startswith("/etc/pki/rpm-gpg/RPM-GPG-KEY-"), req
assert "BEGIN PGP PUBLIC KEY BLOCK" in open(req["keyPath"]).read()
assert any(ours[0] + ":" in t and "lookaside: https://" in t and "/sigstore" in t
           for t in (open(f).read() for f in glob.glob("/etc/containers/registries.d/*.yaml")))
EOF2

echo "== Layering the video drivers"
case $(uname -m) in
    x86_64) drivers="video-drivers-intel video-drivers-amd video-drivers-nvidia" ;;
    *) drivers= ;;
esac
if [ -n "$drivers" ]; then
    before=$(rpm -qa --qf '%{nevra}\n' | sort)
    # shellcheck disable=SC2046
    # gpg-pubkey is rpm's record of an imported key, not a package to lock
    dnf -y -q versionlock add $(rpm -qa --qf '%{name}\n' | grep -vx gpg-pubkey | sort -u) > /dev/null
    # shellcheck disable=SC2086
    dnf -y "${run_repo[@]}" --setopt=install_weak_deps=False --setopt=best=False install $drivers ||
        fail "the video drivers cannot be layered on this image"
    after=$(rpm -qa --qf '%{nevra}\n' | sort)
    changed=$(comm -23 <(echo "$before") <(echo "$after"))
    [ -z "$changed" ] || fail "layering the drivers changed the image's packages: $(echo $changed)"
else
    echo "No drivers to layer on $(uname -m)"
fi

exit "$status"
