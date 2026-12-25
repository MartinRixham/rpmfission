#!/bin/bash
# Deletes the RPMs that publish.sh found are no longer kept, and the releases of
# chroots no longer built:
#
#   publish-cleanup.sh <list>
#
# Run only once gh-pages no longer names them (push-site.sh). dnf clients with
# metadata from before can still fail to download an old build until it expires.
#
# <list> is the file publish.sh wrote, with a line per deletion: "asset <chroot>
# <name>" or "release <chroot>". Without the file there is nothing to delete.
#
# Environment: GH_REPO (owner/name) and GH_TOKEN (allowed to write releases).
set -euo pipefail

list=$1
: "${GH_REPO:?GH_REPO must name the repository}"
[ -f "$list" ] || exit 0

while read -r kind chroot name <&3; do
    case $kind in
        asset) gh release delete-asset "$chroot" "$name" --yes ;;
        release) gh release delete "$chroot" --cleanup-tag --yes ;;
        *) echo "::error::$list: unknown deletion: $kind"; exit 1 ;;
    esac
done 3< "$list"
