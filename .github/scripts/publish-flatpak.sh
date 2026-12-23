#!/bin/bash
# Add freshly built Flatpak bundles to the Flatpak repository on gh-pages.
#
#   publish-flatpak.sh <dir-of-bundles>
#
# The directory holds a *.flatpak bundle per app and architecture, as
# flatpak.yml builds them. One without a bundle keeps its published build.
#
# The apps are those with a manifest in the checkout, <package>/flatpak/<app>.yml,
# next to which <app>.metainfo.xml gives the app's name.
#
# Environment: REPO_URL, REPO_NAME, and GPG_KEY (fingerprint of a secret key in
# the gpg keyring, without a passphrase), which signs the commits and summary.
# SITE_ONLY=<dir> updates that copy of gh-pages instead of pushing, for testing.
#
#   <REPO_URL>/flatpak/                    the repository
#   <REPO_URL>/<REPO_NAME>.flatpakrepo     adds it as a remote
#   <REPO_URL>/<package>.flatpakref        installs the package's app
#
# gh-pages is rewritten as a single commit, as publish.sh does, which keeps
# what it finds there: the two must not run at once (the publish concurrency
# group). Only the newest build is kept, so that the site stays small.
set -euo pipefail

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
    export GIT_INDEX_FILE=$site.index
    git fetch --depth 1 origin gh-pages
    git --work-tree "$site" checkout FETCH_HEAD -- .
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

rm -f "$GIT_INDEX_FILE"
git --work-tree "$site" add -A
tree=$(git write-tree)
export GIT_AUTHOR_NAME="github-actions[bot]"
export GIT_AUTHOR_EMAIL="41898282+github-actions[bot]@users.noreply.github.com"
export GIT_COMMITTER_NAME=$GIT_AUTHOR_NAME GIT_COMMITTER_EMAIL=$GIT_AUTHOR_EMAIL
commit=$(git commit-tree "$tree" -m "Publish Flatpak $(git rev-parse --short HEAD)")
git push -f origin "$commit:refs/heads/gh-pages"
