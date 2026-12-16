#!/bin/bash
# Whether a Fedora release has caught up with a spec that waits for it.
#
#   fedora-ready.sh <release> <arch> <spec>
#
# Fedora's releases do not all get an update on the same day. A spec with a
# "# rpmfission-waits-for-fedora: <binary package>" line, such as one that
# needs Fedora's libraries at its own version, is not built for a release
# whose stable repositories (fedora and updates) have an older version of that
# package than the spec's. The build already published for the release stays
# until then, and update/check-rebuilds.sh reports when the release has
# caught up.
#
# Exits 0 if the spec can be built for the release (always, without such a
# line), 1 if the release is behind, and 2 if the line is malformed or
# Fedora's version cannot be found.
set -euo pipefail

release=$1
arch=$2
spec=$3
re='^#[[:space:]]*rpmfission-waits-for-fedora:[[:space:]]*([A-Za-z0-9._+-]+)[[:space:]]*$'

lines=$(grep -E '^#[[:space:]]*rpmfission-waits-for-fedora:' "$spec" || true)
[ -n "$lines" ] || exit 0
if ! [[ $lines =~ $re ]]; then
    echo "$spec: malformed or repeated line: $lines" >&2
    exit 2
fi
package=${BASH_REMATCH[1]}

ours=$(rpmspec -q --srpm --qf '%{version}\n' \
    --define "fedora $release" --define "dist .fc$release" "$spec" 2> /dev/null) || exit 2

# Retried, as Fedora's mirrors sometimes time out
theirs=
for delay in 10 30 0; do
    theirs=$(dnf repoquery --quiet --refresh --releasever="$release" --forcearch="$arch" \
        --repo=fedora --repo=updates --latest-limit=1 --arch="$arch,noarch" \
        --qf '%{version}\n' "$package" | head -n 1) || theirs=
    [ -z "$theirs" ] || break
    sleep "$delay"
done
if [ -z "$theirs" ]; then
    echo "$spec: cannot find $package in Fedora $release for $arch" >&2
    exit 2
fi

if [ "$(rpm --eval "%{lua: print(rpm.vercmp('$theirs', '$ours'))}")" -lt 0 ]; then
    echo "$(dirname "$spec"): $ours waits for Fedora $release ($arch), which has $package $theirs"
    exit 1
fi
