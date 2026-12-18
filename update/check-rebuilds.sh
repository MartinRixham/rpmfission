#!/bin/bash
# Start the build of each package that waited for a Fedora release to catch up,
# once it has and the package can be built for it.
#
#   check-rebuilds.sh
#
# A spec with a "# rpmfission-waits-for-fedora: <binary package>" line is not
# built for a release that has an older version of that Fedora package (see
# .github/scripts/fedora-ready.sh). Nothing in this repository changes when
# Fedora updates it, so no push starts the build. This compares such a spec
# with the newest published build, for each chroot of FEDORA_RELEASES and
# FEDORA_ARCHES (in build.yml) that it builds for. A chroot still waiting is
# fine; one that is ready but has an older build than the spec is rebuilt, by
# running build.yml for the package.
#
# Only if such a run has already failed for the same commit is it left to a
# person: that opens an issue titled "<pkg>: rebuild failed", or updates the
# body of the open one. A new commit is tried again. Once every chroot that is
# ready has the spec's build the issue is closed. With DRY_RUN=1 the results
# are only printed.
#
# Exits 1 if any package's rebuild failed or could not be started, or if a
# package could not be checked.
#
# Environment: REPO_URL (the published repository's base URL), and, unless
# DRY_RUN=1, GH_TOKEN (with actions: write), GH_REPO, and GITHUB_SHA and
# GITHUB_REF_NAME, which GitHub Actions sets.
set -euo pipefail

: "${REPO_URL:?REPO_URL must name the published repository}"
workflow=.github/workflows/build.yml
releases=$(sed -nE "s/^[[:space:]]*FEDORA_RELEASES:[[:space:]]*'(.*)'.*/\1/p" "$workflow" | jq -r '.[]')
arches=$(sed -nE "s/^[[:space:]]*FEDORA_ARCHES:[[:space:]]*'(.*)'.*/\1/p" "$workflow" | jq -r '.[]')
status=0
to_build=()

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
            echo "$pkg: $chroot has ${published:-no build}, and is ready for $evr"
            rebuild+="- \`$chroot\` has ${published:-no build}, and is ready for $evr"$'\n'
        done
    done
    [ "${DRY_RUN:-0}" = 1 ] && continue

    title="$pkg: rebuild failed"
    issue=$(gh issue list --state open --search "in:title \"$title\"" --json number,title \
        --jq "map(select(.title == \"$title\")) | .[0].number // empty")
    if [ -z "$rebuild" ]; then
        # A chroot that could not be checked may be the one the issue is for
        if [ -n "$issue" ] && [ "$complete" -eq 1 ]; then
            gh issue close "$issue" --comment "Every chroot that is ready for \`$spec\` has its build."
        fi
        continue
    fi

    # The latest run for this package and commit, started here or by hand. Its
    # name is from run-name in build.yml. One that succeeded without publishing
    # the build found Fedora behind, on a mirror that was out of date, and one
    # that was cancelled says nothing, so both are run again.
    if ! run=$(gh run list --workflow build.yml --event workflow_dispatch \
            --commit "$GITHUB_SHA" --limit 50 --json displayTitle,status,conclusion,url |
            jq -r --arg pkg "$pkg" 'map(select(.displayTitle | ltrimstr("Build ") |
                split(" ") | any(. == $pkg or . == "all"))) |
                .[0] // empty | [.status, .conclusion, .url] | join("|")'); then
        echo "::error::$pkg: cannot list the runs of build.yml"
        status=1
        continue
    fi
    IFS='|' read -r run_status conclusion run_url <<< "$run"
    if [ -n "$run" ] && [ "$run_status" != completed ]; then
        echo "$pkg: already being rebuilt: $run_url"
        continue
    fi
    case $conclusion in
        failure|timed_out|startup_failure) ;;
        *)
            to_build+=("$pkg")
            continue
            ;;
    esac
    echo "::error::$pkg: its rebuild failed: $run_url"
    status=1

    body=$(cat <<EOF
Fedora now has the version that \`$spec\` waits for, but [its rebuild]($run_url) failed, so the published build is older:

$rebuild
The rebuild is not started again for the same commit. Push a fix, or if the failure was a passing one, re-run the failed jobs or:

    gh workflow run build.yml -f packages=$pkg

This issue closes itself once the build is published. See \`update/check-rebuilds.sh\`.
EOF
)
    if [ -n "$issue" ]; then
        gh issue edit "$issue" --body "$body" > /dev/null
        echo "$pkg: updated issue #$issue"
    else
        gh issue create --title "$title" --body "$body"
    fi
done

# In one run, as a second would cancel the first while it is queued (see
# concurrency in build.yml)
if [ ${#to_build[@]} -gt 0 ]; then
    if gh workflow run build.yml --ref "$GITHUB_REF_NAME" -f packages="${to_build[*]}"; then
        echo "::notice::Started the rebuild of ${to_build[*]}"
    else
        echo "::error::Cannot start the rebuild of ${to_build[*]}"
        status=1
    fi
fi

exit "$status"
