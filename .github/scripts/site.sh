# shellcheck shell=bash
# Helpers for the scripts that change the site GitHub Pages serves; sourced,
# not run.
#
# Every push to gh-pages starts a Pages deployment, so the scripts do not push.
# Each commits its changes to a local ref, on top of those of the scripts before
# it in the same job, and push-site.sh then pushes them all at once. A script
# that fails commits nothing, so the others' changes can still be pushed.
#
# The site is always a single commit, as it only holds what is served now. A job
# keeps what it finds on gh-pages, so two must not run at once (the publish
# concurrency group).
site_ref=refs/site/gh-pages

# site_checkout <dir>: puts the site, with the changes already committed by this
# job, in an empty directory
site_checkout() {
    local status
    # A separate index so the checkout of main is left alone
    export GIT_INDEX_FILE=$1.index
    if ! git rev-parse -q --verify "$site_ref" > /dev/null; then
        # Only a missing branch means "start fresh"; any other git failure must
        # stop the publish rather than replace the site with an empty one
        if git ls-remote --exit-code --heads origin gh-pages > /dev/null; then
            git fetch --depth 1 origin gh-pages || return
            git update-ref "$site_ref" FETCH_HEAD || return
        else
            status=$?
            [ "$status" -eq 2 ] || return "$status"
            return 0
        fi
    fi
    git --work-tree "$1" checkout "$site_ref" -- .
}

# site_commit <dir> <message>: makes the directory the site to push
site_commit() {
    local tree commit
    rm -f "$GIT_INDEX_FILE"
    git --work-tree "$1" add -A || return
    tree=$(git write-tree) || return
    export GIT_AUTHOR_NAME="github-actions[bot]"
    export GIT_AUTHOR_EMAIL="41898282+github-actions[bot]@users.noreply.github.com"
    export GIT_COMMITTER_NAME=$GIT_AUTHOR_NAME GIT_COMMITTER_EMAIL=$GIT_AUTHOR_EMAIL
    commit=$(git commit-tree "$tree" -m "$2 $(git rev-parse --short HEAD)") || return
    git update-ref "$site_ref" "$commit"
}
