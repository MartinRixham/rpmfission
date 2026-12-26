#!/bin/bash
# Produce the vendored Go module tarball (Source1) from the upstream tarball.
# Called by .copr/srpm.sh with the upstream sources already downloaded into
# the current directory.
set -euo pipefail

name=wtf
version=$(rpmspec -q --qf '%{version}\n' --srpm "$(dirname "$0")/$name.spec")

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

tar -xzf "$name-$version.tar.gz" -C "$work"
(
    cd "$work/$name-$version"
    go mod vendor
    # go mod vendor does not know this spelling of the license's file name
    module=github.com/wtfutil/spotigopher
    install -pm 0644 "$(go list -mod=mod -m -f '{{.Dir}}' $module)/LICENCE.md" \
        "vendor/$module/LICENCE.md"
)
tar -cJf "$name-$version-vendor.tar.xz" -C "$work/$name-$version" vendor
