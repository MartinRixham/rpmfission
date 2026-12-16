#!/bin/bash
# Keep an issue open for each package that waited for a Fedora release to
# catch up, once it has and the package can be built for it.
#
#   check-rebuilds.sh
#
# A spec with a "# rpmfission-waits-for-fedora: <binary package>" line is not
# built for a release that has an older version of that Fedora package (see
# .github/scripts/fedora-ready.sh). Nothing in this repository changes when
# Fedora updates it, so nothing starts the build. This compares such a spec
# with the newest published build, for each chroot of FEDORA_RELEASES and
# FEDORA_ARCHES (in build.yml) that it builds for. A chroot still waiting is
# fine; one that is ready but has an older build than the spec is not.
#
# That opens an issue titled "<pkg>: rebuild needed", or updates the body of
# the open one; once every chroot has the spec's build the issue is closed.
# With DRY_RUN=1 the results are only printed.
#
# Exits 1 if any package needs a rebuild or could not be checked.
#
# Environment: REPO_URL (the published repository's base URL), and GH_TOKEN
# and GH_REPO unless DRY_RUN=1.
set -euo pipefail

: "${REPO_URL:?REPO_URL must name the published repository}"
workflow=.github/workflows/build.yml
releases=$(sed -nE "s/^[[:space:]]*FEDORA_RELEASES:[[:space:]]*'(.*)'.*/\1/p" "$workflow" | jq -r '.[]')
arches=$(sed -nE "s/^[[:space:]]*FEDORA_ARCHES:[[:space:]]*'(.*)'.*/\1/p" "$workflow" | jq -r '.[]')
status=0

for spec in */*.spec; do
    grep -qE '^#[[:space:]]*rpmfission-waits-for-fedora:' "$spec" || continue
    pkg=$(dirname "$spec")
    rebuild=
    complete=1

    for release in $releases; do
        .github/scripts/release-ok.sh "$release" "$spec" || continue
        IFS='|' read -r name evr exclusive exclude < <(rpmspec -q --srpm \
            --define "fedora $release" --define "dist .fc$release" \
            --qf '%{name}|%{version}-%{release}|[%{EXCLUSIVEARCH} ]|[%{EXCLUDEARCH} ]\n' \
            "$spec" 2> /dev/null) || true
        if [ -z "${evr:-}" ]; then
            echo "::error::$pkg: cannot read the spec for Fedora $release"
            status=1
            complete=0
            continue
        fi

        for arch in $arches; do
            [[ -z ${exclusive// } || " $exclusive " == *" $arch "* ]] || continue
            [[ " $exclude " != *" $arch "* ]] || continue
            chroot=fedora-$release-$arch

            rc=0
            .github/scripts/fedora-ready.sh "$release" "$arch" "$spec" || rc=$?
            [ "$rc" -ne 1 ] || continue
            if [ "$rc" -ne 0 ]; then
                echo "::error::$pkg: cannot tell whether Fedora $release is ready"
                status=1
                complete=0
                continue
            fi

            if ! all=$(dnf repoquery --quiet --refresh --forcearch="$arch" \
                    --repofrompath=rpmfission-published,"$REPO_URL/$chroot/" \
                    --setopt=rpmfission-published.skip_if_unavailable=False \
                    --repo=rpmfission-published --latest-limit=1 \
                    --qf '%{source_name} %{version}-%{release}\n'); then
                echo "::error::$pkg: cannot read the published $chroot repository"
                status=1
                complete=0
                continue
            fi
            published=$(awk -v name="$name" '$1 == name { print $2; exit }' <<< "$all")
            if [ -n "$published" ] &&
               [ "$(rpm --eval "%{lua: print(rpm.ver('$published') < rpm.ver('$evr') and 1 or 0)}")" = 0 ]; then
                echo "$pkg: $chroot has $published"
                continue
            fi
            echo "::error::$pkg: $chroot has ${published:-no build}, and is ready for $evr"
            rebuild+="- \`$chroot\` has ${published:-no build}, and is ready for $evr"$'\n'
            status=1
        done
    done
    [ "${DRY_RUN:-0}" = 1 ] && continue

    title="$pkg: rebuild needed"
    issue=$(gh issue list --state open --search "in:title \"$title\"" --json number,title \
        --jq "map(select(.title == \"$title\")) | .[0].number // empty")
    if [ -z "$rebuild" ]; then
        # A chroot that could not be checked may be the one the issue is for
        if [ -n "$issue" ] && [ "$complete" -eq 1 ]; then
            gh issue close "$issue" --comment "Every chroot that is ready for \`$spec\` has its build."
        fi
        continue
    fi

    body=$(cat <<EOF
Fedora now has the version that \`$spec\` waits for, but the published build is older:

$rebuild
Run the [Build RPMs](https://github.com/${GH_REPO:-}/actions/workflows/build.yml) workflow with \`$pkg\` as its packages, or:

    gh workflow run build.yml -f packages=$pkg

If that has been done, its build or tests failed. This issue closes itself once the build is published. See \`update/check-rebuilds.sh\`.
EOF
)
    if [ -n "$issue" ]; then
        gh issue edit "$issue" --body "$body" > /dev/null
        echo "$pkg: updated issue #$issue"
    else
        gh issue create --title "$title" --body "$body"
    fi
done

exit "$status"
