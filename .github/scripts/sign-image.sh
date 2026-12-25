#!/bin/bash
# Signs the Silverblue images that build-image.yml pushed as
# <IMAGE_REPO>:<release>-candidate, with the repository's RPM signing key, and
# moves each <release> tag to its image once the signature can be fetched:
#
#   sign-image.sh sign <dir>
#   push-site.sh
#   sign-image.sh tag <dir>
#
# <dir> holds a file per release, named after it, with the digest of that
# release's candidate. Run from a checkout of the repository, as root in a Fedora
# container, where it installs the signature policy for IMAGE_REPO
# (rpmfission-image-trust, from the published repository), with the key in gpg's
# keyring and:
#
#   IMAGE_REPO   ghcr.io/<owner>/<repo>-silverblue
#   REPO_URL     where gh-pages is served
#   REPO_NAME    the name of its .repo file
#   GPG_KEY      the key's fingerprint
#   GH_TOKEN     allowed to push packages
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
# The signatures are committed for push-site.sh to push (see site.sh). They
# are kept for the new images and for those the tags
# pointed at before, for clients still upgrading to them; older ones are
# deleted.
set -euo pipefail

# shellcheck source=.github/scripts/site.sh
. "$(dirname "$0")/site.sh"

usage="usage: sign-image.sh sign|tag <dir>"
phase=${1:?$usage}
candidates=${2:?$usage}
case $phase in
    sign|tag) ;;
    *) echo "$usage" >&2; exit 2 ;;
esac
: "${IMAGE_REPO:?}" "${REPO_URL:?}" "${REPO_NAME:?}" "${GPG_KEY:?}" "${GH_TOKEN:?}" "${FEDORA_RELEASES:?}"
sigdir=sigstore/${IMAGE_REPO#*/}

shopt -s nullglob
releases=()
for file in "$candidates"/*; do
    releases+=("$(basename "$file")")
done
if [ ${#releases[@]} -eq 0 ]; then
    echo "No images to sign"
    exit 0
fi

# The policy clients get, from the published package, to check the signature
# with before the tag moves
if ! rpm -q rpmfission-image-trust > /dev/null; then
    curl -fsSL --retry 5 "$REPO_URL/$REPO_NAME.repo" -o "/etc/yum.repos.d/$REPO_NAME.repo"
    dnf -y install rpmfission-image-trust
fi
if ! grep -qF "\"$IMAGE_REPO\"" /etc/containers/policy.json; then
    echo "::error::/etc/containers/policy.json has no signature policy for $IMAGE_REPO"
    exit 1
fi

skopeo login "${IMAGE_REPO%%/*}" -u "${GITHUB_ACTOR:?}" --password-stdin <<< "$GH_TOKEN"

sign() {
    local site work release digest manifest dir
    site=$(mktemp -d)
    work=$(mktemp -d)
    site_checkout "$site"

    # The images the tags point at now, whose signatures stay
    local -A keep=()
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

    site_commit "$site" "Sign Silverblue images"
}

tag() {
    local release digest url try tagged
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
}

"$phase"
