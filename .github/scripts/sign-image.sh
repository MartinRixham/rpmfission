#!/bin/bash
# Signs the Silverblue images that build-image.yml pushed as
# <IMAGE_REPO>:<release>-candidate, with the repository's RPM signing key, and
# moves each <release> tag to its image once the signature can be fetched:
#
#   sign-image.sh <dir>
#
# <dir> holds a file per release, named after it, with the digest of that
# release's candidate. Run from a checkout of the repository, where the
# signature policy for IMAGE_REPO is installed (rpmfission-image-trust), with
# the key in gpg's keyring and:
#
#   IMAGE_REPO   ghcr.io/<owner>/<repo>-silverblue
#   REPO_URL     where gh-pages is served
#   GPG_KEY      the key's fingerprint
#   GH_TOKEN     allowed to push packages and gh-pages
#   FEDORA_RELEASES  as in build.yml
#
# ghcr.io cannot store GPG signatures, so they go on gh-pages as
# containers/image's lookaside layout,
# sigstore/<owner>/<repo>-silverblue@sha256=<hex>/signature-1, which
# rpmfission-image-trust points clients at. Each names the image's tag, as rpm-ostree
# checks it. The tag only moves after GitHub Pages serves the signature, so
# no client ever sees an image it cannot verify, and the move itself is a
# pull that the signature policy must accept.
#
# gh-pages is rewritten as a single commit, as publish.sh does, which keeps
# what it finds there: the two must not run at once (the publish concurrency
# group). Signatures are kept for the new images and for those the tags
# pointed at before, for clients still upgrading to them; older ones are
# deleted.
set -euo pipefail

candidates=${1:?usage: sign-image.sh <dir>}
: "${IMAGE_REPO:?}" "${REPO_URL:?}" "${GPG_KEY:?}" "${GH_TOKEN:?}" "${FEDORA_RELEASES:?}"
sigdir=sigstore/${IMAGE_REPO#*/}

if ! grep -qF "\"$IMAGE_REPO\"" /etc/containers/policy.json; then
    echo "::error::/etc/containers/policy.json has no signature policy for $IMAGE_REPO"
    exit 1
fi

shopt -s nullglob
releases=()
for file in "$candidates"/*; do
    releases+=("$(basename "$file")")
done
if [ ${#releases[@]} -eq 0 ]; then
    echo "No images to sign"
    exit 0
fi

skopeo login "${IMAGE_REPO%%/*}" -u "${GITHUB_ACTOR:?}" --password-stdin <<< "$GH_TOKEN"

site=$(mktemp -d)
work=$(mktemp -d)
export GIT_INDEX_FILE=$site.index
git fetch --depth 1 origin gh-pages
git --work-tree "$site" checkout FETCH_HEAD -- .

# The images the tags point at now, whose signatures stay
declare -A keep=()
for release in $(jq -r '.[]' <<< "$FEDORA_RELEASES"); do
    if digest=$(skopeo inspect --retry-times 3 --format '{{.Digest}}' \
            "docker://$IMAGE_REPO:$release" 2> /dev/null); then
        keep[$digest]=1
    fi
done

for release in "${releases[@]}"; do
    digest=$(< "$candidates/$release")
    keep[$digest]=1
    manifest=$work/$release.manifest
    skopeo inspect --retry-times 3 --raw "docker://$IMAGE_REPO@$digest" > "$manifest"
    if [ "sha256:$(sha256sum < "$manifest" | cut -d' ' -f1)" != "$digest" ]; then
        echo "::error::The manifest of $IMAGE_REPO@$digest does not match its digest"
        exit 1
    fi
    dir=$site/$sigdir@${digest/:/=}
    mkdir -p "$dir"
    skopeo standalone-sign -o "$dir/signature-1" "$manifest" "$IMAGE_REPO:$release" "$GPG_KEY"
    skopeo standalone-verify "$manifest" "$IMAGE_REPO:$release" "$GPG_KEY" "$dir/signature-1"
done

for dir in "$site/$sigdir"@sha256=*; do
    digest=${dir##*@}
    digest=${digest/=/:}
    if [ -z "${keep[$digest]:-}" ]; then
        echo "Deleting the signature of $digest"
        rm -rf "$dir"
    fi
done

rm -f "$GIT_INDEX_FILE"
git --work-tree "$site" add -A
tree=$(git write-tree)
export GIT_AUTHOR_NAME="github-actions[bot]"
export GIT_AUTHOR_EMAIL="41898282+github-actions[bot]@users.noreply.github.com"
export GIT_COMMITTER_NAME=$GIT_AUTHOR_NAME GIT_COMMITTER_EMAIL=$GIT_AUTHOR_EMAIL
commit=$(git commit-tree "$tree" -m "Sign Silverblue images $(git rev-parse --short HEAD)")
git push -f origin "$commit:refs/heads/gh-pages"

for release in "${releases[@]}"; do
    digest=$(< "$candidates/$release")
    url=$REPO_URL/$sigdir@${digest/:/=}/signature-1
    # GitHub Pages usually deploys within a minute or two
    for try in $(seq 60); do
        curl -fsS -o /dev/null "$url" 2> /dev/null && break
        if [ "$try" -eq 60 ]; then
            echo "::error::GitHub Pages did not serve $url within 15 minutes"
            exit 1
        fi
        sleep 15
    done

    # Pulled by digest, so the policy checks the signature (the blobs are
    # already in the repository and are not copied). containers/image cannot
    # write signatures to an HTTP lookaside, and the one on gh-pages applies
    # to the tag anyway.
    skopeo copy --retry-times 3 --preserve-digests --remove-signatures \
        "docker://$IMAGE_REPO@$digest" "docker://$IMAGE_REPO:$release"
    tagged=$(skopeo inspect --retry-times 3 --format '{{.Digest}}' "docker://$IMAGE_REPO:$release")
    if [ "$tagged" != "$digest" ]; then
        echo "::error::$IMAGE_REPO:$release is $tagged, not the signed $digest"
        exit 1
    fi
    echo "Signed $IMAGE_REPO:$release ($digest)" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
done
