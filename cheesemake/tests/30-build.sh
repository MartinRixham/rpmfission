#!/bin/bash
# Installed, cmk builds, tests and runs upstream's modules and executable
# examples with only the package's hard dependencies and a compiler, and finds
# the plugins the package installs.
set -euo pipefail

# Without weak dependencies, so that a missing hard one shows. The base image
# leaves out documentation, where the examples are
dnf -y -q --setopt=install_weak_deps=False --setopt=tsflags= \
    install cheesemake gcc check-devel > /dev/null

cp -R /usr/share/doc/cheesemake/example "$WORKDIR"
cd "$WORKDIR/example"
(cd modules && cmk package)
(cd executable && cmk run && cmk clean && test ! -e build)

# The version plugin, which checks a library's version with pkg-config: one
# version that is there, and one that is not
cd plugins
jq '.plugins |= map(select(.name == "version"))' recipe.json > edited
mv edited recipe.json
cmk validate
jq '.plugins[0].config.check["min-version"] = "98"' recipe.json > edited
mv edited recipe.json
if cmk validate; then
    echo "FAIL: the version plugin accepted a version that is too old"
    exit 1
fi
