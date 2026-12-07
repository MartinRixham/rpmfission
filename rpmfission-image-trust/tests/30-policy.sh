#!/bin/bash
# Installed, the package makes the image's signature required, by the
# repository's key, keeping Fedora's own policy, and its signatures looked
# for beside the repository; removed, it leaves the policy as it was.
set -euo pipefail

dnf -y -q install containers-common python3 > /dev/null
cp /etc/containers/policy.json "$WORKDIR/before.json"
dnf -y -q install rpmfission-image-trust > /dev/null

python3 - "$WORKDIR/before.json" <<'PY'
import json, sys
before = json.load(open(sys.argv[1]))
after = json.load(open("/etc/containers/policy.json"))
image = "ghcr.io/martinrixham/rpmfission-silverblue"
docker = after["transports"]["docker"]
assert docker.pop(image) == [{"type": "signedBy", "keyType": "GPGKeys",
    "keyPath": "/etc/pki/rpm-gpg/RPM-GPG-KEY-rpmfission"}], after
# Fedora's own policy may have no docker transport for the entry to join
if not docker:
    del after["transports"]["docker"]
if not after["transports"]:
    del after["transports"]
assert after == before, (after, before)
PY
grep -q 'lookaside: https://martinrixham.github.io/rpmfission/sigstore' \
    /etc/containers/registries.d/rpmfission.yaml
dnf -y -q remove rpmfission-image-trust > /dev/null
python3 -c 'import json, sys; assert json.load(open("/etc/containers/policy.json")) == json.load(open(sys.argv[1]))' \
    "$WORKDIR/before.json"
echo OK
