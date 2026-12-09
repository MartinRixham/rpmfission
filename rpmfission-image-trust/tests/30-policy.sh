#!/bin/bash
# Installed, the package makes the image's signature required, by the
# repository's key, and the default reject, as rpm-ostree requires, keeping
# what Fedora's own policy accepts, and its signatures looked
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
# rpm-ostree's ostree-image-signed refuses an insecureAcceptAnything default;
# each transport accepts anything instead, so the rest is accepted as before
insecure = [{"type": "insecureAcceptAnything"}]
assert before["default"] == insecure, before
assert after["default"] == [{"type": "reject"}], after
after["default"] = insecure
for t, scopes in list(after["transports"].items()):
    if "" not in before.get("transports", {}).get(t, {}):
        assert scopes.pop("") == insecure, (t, after)
    # Fedora's own policy may have no map for the entries to join
    if not scopes:
        del after["transports"][t]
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
