#!/bin/bash
# Add freshly built Flatpak bundles to the Flatpak repository on gh-pages.
#
#   publish-flatpak.sh <dir-of-bundles>
#
# The directory holds a *.flatpak bundle per app and architecture, as
# flatpak.yml builds them. One without a bundle keeps its published build.
#
# The apps are those with a manifest in the checkout, <package>/flatpak/<app>.yml,
# next to which <app>.metainfo.xml gives the app's name. A published app without
# one is removed, with its .flatpakref.
#
# Environment: REPO_URL, REPO_NAME, and GPG_KEY (fingerprint of a secret key in
# the gpg keyring, without a passphrase), which signs the commits and summary.
# SITE_ONLY=<dir> only updates that copy of gh-pages, for testing.
#
#   <REPO_URL>/flatpak/                    the repository
#   <REPO_URL>/<REPO_NAME>.flatpakrepo     adds it as a remote
#   <REPO_URL>/<package>.flatpakref        installs the package's app
#
# The changes are committed for push-site.sh to push (see site.sh). Only the
# newest build is kept, so that the site stays small.
set -euo pipefail

# shellcheck source=.github/scripts/site.sh
. "$(dirname "$0")/site.sh"

bundles=$(realpath "$1")
: "${REPO_URL:?}" "${REPO_NAME:?}" "${GPG_KEY:?}"
root=$(realpath "$(dirname "$0")/../..")
branch=stable

shopt -s nullglob
files=("$bundles"/*.flatpak)
if [ ${#files[@]} -eq 0 ]; then
    echo "No Flatpaks to publish"
    exit 0
fi

if [ -n "${SITE_ONLY:-}" ]; then
    site=$(realpath "$SITE_ONLY")
else
    site=$(mktemp -d)
    site_checkout "$site"
fi

repo=$site/flatpak
if [ ! -f "$repo/config" ]; then
    ostree init --repo="$repo" --mode=archive
fi
# git does not keep empty directories, without which ostree does not open it
mkdir -p "$repo"/{extensions,objects,refs/{heads,mirrors,remotes},state,tmp/cache}

for file in "${files[@]}"; do
    flatpak build-import-bundle --no-update-summary --gpg-sign="$GPG_KEY" "$repo" "$file"
done
for ref in "$repo"/refs/heads/app/*; do
    app=$(basename "$ref")
    manifests=("$root"/*/flatpak/"$app".yml)
    [ ${#manifests[@]} -eq 0 ] || continue
    echo "Removing $app, which has no manifest"
    ostree refs --repo="$repo" --delete "app/$app"
done
for ref in "$site"/*.flatpakref; do
    manifests=("$root/$(basename "$ref" .flatpakref)"/flatpak/*.yml)
    [ ${#manifests[@]} -gt 0 ] || rm "$ref"
done
flatpak build-update-repo --title="$REPO_NAME" --default-branch="$branch" \
    --gpg-sign="$GPG_KEY" --generate-static-deltas --prune --prune-depth=0 "$repo"
rm -rf "$repo/tmp" "$repo/.lock"

key=$(gpg --batch --export "$GPG_KEY" | base64 --wrap=0)
cat > "$site/$REPO_NAME.flatpakrepo" <<EOF
[Flatpak Repo]
Title=$REPO_NAME
Url=$REPO_URL/flatpak/
DefaultBranch=$branch
GPGKey=$key
EOF
for manifest in "$root"/*/flatpak/*.yml; do
    app=$(basename "$manifest" .yml)
    package=$(basename "$(dirname "$(dirname "$manifest")")")
    # An app whose first build failed is not in the repository
    [ -d "$repo/refs/heads/app/$app" ] || continue
    title=$(sed -nE 's|^  <name>(.*)</name>$|\1|p' "${manifest%.yml}.metainfo.xml")
    if [ -z "$title" ]; then
        echo "::error::${manifest%.yml}.metainfo.xml has no name"
        exit 1
    fi
    cat > "$site/$package.flatpakref" <<EOF
[Flatpak Ref]
Title=$title
Name=$app
Branch=$branch
Url=$REPO_URL/flatpak/
SuggestRemoteName=$REPO_NAME
RuntimeRepo=https://dl.flathub.org/repo/flathub.flatpakrepo
IsRuntime=false
GPGKey=$key
EOF
done
echo "The Flatpak repository is $(du -sh "$repo" | cut -f1), in $(find "$repo" -type f | wc -l) files"
[ -z "${SITE_ONLY:-}" ] || exit 0

site_commit "$site" "Publish Flatpak"
