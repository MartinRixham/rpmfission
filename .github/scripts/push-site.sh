#!/bin/bash
# Pushes the changes that publish.sh, publish-flatpak.sh and sign-image.sh made
# to the site in this job, if any, to gh-pages. The one push starts the one
# GitHub Pages deployment (see site.sh).
set -euo pipefail

# shellcheck source=.github/scripts/site.sh
. "$(dirname "$0")/site.sh"

if ! git rev-parse -q --verify "$site_ref" > /dev/null; then
    echo "Nothing to push"
    exit 0
fi
git push -f origin "$site_ref:refs/heads/gh-pages"
