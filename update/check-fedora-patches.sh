#!/bin/bash
# Compare the patches of specs that carry Fedora's patches with Fedora's own
# spec, and keep an issue open for each package and release that differs.
#
#   check-fedora-patches.sh
#
# A spec opts in with
#   # rpmfission-fedora-patches: <Fedora source package>
# and is compared, by patch file name, with Fedora's spec of that package,
# for each release in FEDORA_RELEASES (in build.yml) that the spec builds for
# (see release-ok.sh). Fedora's spec is that of the build the release ships
# (the latest in its fedora and updates repositories, not one still in
# testing), as of the dist-git commit Koji built it from, so a patch Fedora
# has committed but not yet released is not reported early. If our version is
# newer than the shipped one, so that Fedora has released no spec for it, the
# spec is instead the latest on the release's dist-git branch (fNN, or rawhide
# for a release not yet branched). Fedora's patch names are those of the files
# it downloads, so a URL patch counts by its "#/<name>" or its basename. Name a
# local copy of a Fedora patch the same as Fedora's file.
#
# Fedora patches deliberately left out, and patches of our own, go on
#   # rpmfission-fedora-patches-ignore: <file> [<file> ...]
# lines, each with a comment saying why.
#
# A difference opens an issue titled "<pkg>: patches differ from Fedora <N>",
# or updates the body of the open one; once the patches match again the issue
# is closed. With DRY_RUN=1 the differences are only printed.
#
# Exits 1 if any package's patches differ or could not be compared.
#
# Environment: GH_TOKEN and GH_REPO, unless DRY_RUN=1.
set -euo pipefail

releases=$(sed -nE "s/^[[:space:]]*FEDORA_RELEASES:[[:space:]]*'(.*)'.*/\1/p" .github/workflows/build.yml |
    jq -r '.[]')
work=$(mktemp -d)
status=0

# Patch file names of a spec, one per line, sorted. rpmspec expands macros and
# conditionals as for the given release, reading the files the spec %includes
# from the spec's directory.
patch_names() {
    local spec=$1 release=$2
    rpmspec -P --define "fedora $release" --define "dist .fc$release" \
        --define "_sourcedir $(cd "$(dirname "$spec")" && pwd)" "$spec" |
        sed -nE 's/^Patch[0-9]*:[[:space:]]*([^[:space:]]+).*/\1/p' |
        sed -E 's|.*#/||; s|.*/||' | sort -u
}

for spec in */*.spec; do
    pkg=$(dirname "$spec")
    fedora_pkg=$(sed -nE 's/^#[[:space:]]*rpmfission-fedora-patches:[[:space:]]*([^[:space:]]+)[[:space:]]*$/\1/p' "$spec" | head -n 1)
    [ -n "$fedora_pkg" ] || continue
    ignored=$(sed -nE 's/^#[[:space:]]*rpmfission-fedora-patches-ignore:(.*)/\1/p' "$spec" |
        tr -s ' \t' '\n' | sed '/^$/d' | sort -u)

    for release in $releases; do
        .github/scripts/release-ok.sh "$release" "$spec" || continue

        # The build the release ships, and the dist-git commit it was built from
        nvr=$(dnf repoquery --quiet --releasever="$release" --repo=fedora-source --repo=updates-source \
            --latest-limit=1 --qf '%{name}-%{version}-%{release}\n' "$fedora_pkg" | head -n 1) || nvr=
        if [ -z "$nvr" ]; then
            echo "::error::$pkg: no $fedora_pkg source package in Fedora $release"
            status=1
            continue
        fi
        shipped=${nvr%-*}
        shipped=${shipped##*-}
        ours_version=$(rpmspec -q --srpm --qf '%{version}\n' \
            --define "fedora $release" --define "dist .fc$release" "$spec" 2>/dev/null)

        mkdir -p "$work/$fedora_pkg-$release"
        fedora_spec=$work/$fedora_pkg-$release/$fedora_pkg.spec
        if [ "$(rpm --eval "%{lua: print(rpm.vercmp('$ours_version', '$shipped'))}")" -le 0 ]; then
            ref=$(curl -sf --retry 3 -H 'Content-Type: text/xml' https://koji.fedoraproject.org/kojihub \
                -d "<?xml version=\"1.0\"?><methodCall><methodName>getBuild</methodName><params><param><value><string>$nvr</string></value></param></params></methodCall>" |
                tr -d '\n' | sed -nE 's|.*<name>source</name><value><string>[^<#]*#([0-9a-f]{40})<.*|\1|p') || ref=
            if [ -z "$ref" ]; then
                echo "::error::$pkg: cannot find the dist-git commit of Fedora $release's $nvr"
                status=1
                continue
            fi
            fedora=$nvr
        else
            ref=f$release
            if ! curl -sfI --retry 3 -o /dev/null "https://src.fedoraproject.org/rpms/$fedora_pkg/raw/$ref/f/$fedora_pkg.spec"; then
                ref=rawhide
            fi
            fedora="$fedora_pkg on $ref, as $ours_version is newer than the shipped $nvr"
        fi
        url=https://src.fedoraproject.org/rpms/$fedora_pkg/raw/$ref/f/$fedora_pkg.spec
        if ! curl -sfL --retry 3 --retry-all-errors -o "$fedora_spec" "$url"; then
            echo "::error::$pkg: cannot fetch Fedora's $fedora_pkg.spec ($fedora) for Fedora $release"
            status=1
            continue
        fi

        # Fetch the dist-git files the spec %includes as %{SOURCE<n>}, which
        # rpmspec reads while parsing it.
        fetched=1
        for n in $(sed -nE 's/^%include[[:space:]]+%\{SOURCE([0-9]+)\}.*/\1/p' "$fedora_spec" | sort -u); do
            file=$(sed -nE "s/^Source$n:[[:space:]]*([^[:space:]]+).*/\1/p" "$fedora_spec" | head -n 1)
            if [ -z "$file" ] || [[ $file == */* ]] ||
               ! curl -sfL --retry 3 --retry-all-errors -o "$work/$fedora_pkg-$release/$file" \
                   "https://src.fedoraproject.org/rpms/$fedora_pkg/raw/$ref/f/$file"; then
                echo "::error::$pkg: cannot fetch Source$n${file:+ ($file)}, which Fedora's $fedora_pkg.spec includes, for Fedora $release"
                fetched=0
                break
            fi
        done
        if [ "$fetched" = 0 ]; then
            status=1
            continue
        fi

        if ! ours=$(patch_names "$spec" "$release") ||
           ! theirs=$(patch_names "$fedora_spec" "$release"); then
            echo "::error::$pkg: cannot read the patches of the specs for Fedora $release"
            status=1
            continue
        fi
        missing=$(comm -13 <(echo "$ours") <(echo "$theirs") | comm -23 - <(echo "$ignored") | sed '/^$/d')
        extra=$(comm -23 <(echo "$ours") <(echo "$theirs") | comm -23 - <(echo "$ignored") | sed '/^$/d')

        title="$pkg: patches differ from Fedora $release"
        if [ -z "$missing$extra" ]; then
            echo "$pkg: patches match Fedora $release ($fedora)"
        else
            echo "::error::$pkg: patches differ from Fedora $release ($fedora)"
            status=1
            [ -z "$missing" ] || sed 's/^/  only in Fedora: /' <<< "$missing"
            [ -z "$extra" ] || sed 's/^/  only here: /' <<< "$extra"
        fi
        [ "${DRY_RUN:-0}" = 1 ] && continue

        issue=$(gh issue list --state open --search "in:title \"$title\"" --json number,title \
            --jq "map(select(.title == \"$title\")) | .[0].number // empty")
        if [ -z "$missing$extra" ]; then
            if [ -n "$issue" ]; then
                gh issue close "$issue" --comment "The patches of \`$spec\` match Fedora $release's ($fedora) again."
            fi
            continue
        fi

        body=$(
            echo "The patches of \`$spec\` differ from those of [Fedora $release's spec]($(sed 's|/raw/|/blob/|' <<< "$url")) ($fedora)."
            echo
            if [ -n "$missing" ]; then
                echo "Only in Fedora:"
                echo
                sed 's/^/- `/; s/$/`/' <<< "$missing"
                echo
            fi
            if [ -n "$extra" ]; then
                echo "Only here (Fedora dropped them, or they are our own):"
                echo
                sed 's/^/- `/; s/$/`/' <<< "$extra"
                echo
            fi
            echo "Carry the patch, or list it on a \`# rpmfission-fedora-patches-ignore:\` line in the spec with the reason. This issue closes itself once the patches match. See \`update/check-fedora-patches.sh\`."
        )
        if [ -n "$issue" ]; then
            gh issue edit "$issue" --body "$body" > /dev/null
            echo "$pkg: updated issue #$issue"
        else
            gh issue create --title "$title" --body "$body"
        fi
    done
done

rm -rf "$work"
exit "$status"
