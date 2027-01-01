#!/bin/bash
# Download what Meson would (Source2): Tree-sitter and its grammars, and the
# language servers that Fedora does not have, for both architectures. Meson
# checks them against the checksums in lsc's wraps. Called by .copr/srpm.sh
# with the upstream sources already downloaded into the current directory.
set -euo pipefail

name=language-server-client
spec=$(dirname "$0")/$name.spec
version=$(rpmspec -q --qf '%{version}\n' --srpm "$spec")
prakriti=$(sed -nE 's/^%global prakriti_version +//p' "$spec")

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

tar -xzf "$name-$version.tar.gz" -C "$work"
src=$work/$name-$version

# The tarball does not say which commit the submodule is at, but upstream's
# Flatpak manifest has the same version
if ! grep -qF "\"tag\": \"v$prakriti\"" "$src/io.github.martinrixham.lsc.json"; then
    echo "lsc $version does not use Prakriti $prakriti: set prakriti_version to match" >&2
    exit 1
fi

meson subprojects download --sourcedir "$src"
meson subprojects download --sourcedir "$src/language-server" \
    bash-language-server pyright typescript-aarch64 typescript-x86_64 vscode-css vscode-json

tar -cJf "$name-$version-packagecache.tar.xz" -C "$src" \
    --transform "s|^|$name-$version/|" \
    grammar/packagecache language-server/subprojects/packagecache
