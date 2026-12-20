#!/bin/bash
# Add freshly built Flatpak bundles to the Flatpak repository on gh-pages.
#
#   publish-flatpak.sh <dir-of-bundles>
#
# The directory holds a *.flatpak bundle per architecture, as flatpak.yml
# builds them. An architecture without one keeps its published build.
#
# Environment: REPO_URL, REPO_NAME, and GPG_KEY (fingerprint of a secret key in
# the gpg keyring, without a passphrase), which signs the commits and summary.
# SITE_ONLY=<dir> updates that copy of gh-pages instead of pushing, for testing.
#
#   <REPO_URL>/flatpak/                    the repository
#   <REPO_URL>/<REPO_NAME>.flatpakrepo     adds it as a remote
#   <REPO_URL>/zellij-toolbox.flatpakref   installs the app
#
# gh-pages is rewritten as a single commit, as publish.sh does, which keeps
# what it finds there: the two must not run at once (the publish concurrency
# group). Only the newest build is kept, so that the site stays small.
set -euo pipefail

bundles=$(realpath "$1")
: "${REPO_URL:?}" "${REPO_NAME:?}" "${GPG_KEY:?}"
app=io.github.martinrixham.ZellijToolbox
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
cat > "$site/zellij-toolbox.flatpakref" <<EOF
[Flatpak Ref]
Title=Zellij Toolbox
Name=$app
Branch=$branch
Url=$REPO_URL/flatpak/
SuggestRemoteName=$REPO_NAME
RuntimeRepo=https://dl.flathub.org/repo/flathub.flatpakrepo
IsRuntime=false
GPGKey=$key
EOF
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
