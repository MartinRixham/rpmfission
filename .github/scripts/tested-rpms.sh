#!/bin/bash
# Collects the RPMs of a run of build.yml whose tests passed:
#
#   tested-rpms.sh <built> <tested> <out>
#
# <built> holds the rpms-<pkg>-<chroot> artifacts, a directory each, and
# <tested> the contents of the tested-<pkg>-<chroot> ones, an empty file each,
# named <pkg>-<chroot>. The RPMs go in <out>/<chroot>/.
#
# download-artifact makes no directory for an artifact when it is the only one,
# so <built> then holds that artifact's <chroot>/ itself.
set -euo pipefail

built=$1
tested=$2
out=$3

mkdir -p "$out"
for dir in "$built"/fedora-*; do
    [ -d "$dir" ] || continue
    chroot=$(basename "$dir")
    # Only a build has a tested file, so one for the chroot is this build's
    if ! compgen -G "$tested/*-$chroot" > /dev/null; then
        echo "::warning::The build for $chroot left out: its tests did not pass"
        continue
    fi
    cp -a "$dir" "$out"/
done
for dir in "$built"/rpms-*; do
    [ -d "$dir" ] || continue
    name=$(basename "$dir")
    name=${name#rpms-}
    chroot=$(grep -oE 'fedora-[0-9]+-[a-z0-9_]+$' <<< "$name")
    package=${name%-"$chroot"}
    if [ ! -e "$tested/$package-$chroot" ]; then
        echo "::warning::$package for $chroot left out: its tests did not pass"
        continue
    fi
    cp -a "$dir"/. "$out"/
done
