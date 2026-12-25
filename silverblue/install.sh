#!/bin/bash
# Runs in the image build (see Containerfile): replaces Fedora's ffmpeg-free
# and its -free libraries with this repository's ffmpeg, as
# "dnf swap ffmpeg-free ffmpeg --allowerasing" does on Fedora, and fails if
# that removes anything else. Also installs rpmfission-image-trust, the
# image's own signature policy. RUN_REPO, if set, is the URL of a repository
# whose RPMs are taken ahead of the published ones.
set -euo pipefail

run_repo=()
if [ -n "${RUN_REPO:-}" ]; then
    run_repo=(--repofrompath="rpmfission-run,$RUN_REPO" --setopt=rpmfission-run.priority=1
        --setopt=rpmfission-run.gpgcheck=0 --setopt=rpmfission-run.skip_if_unavailable=False)
fi

before=$(rpm -qa --qf '%{name}\n' | sort -u)
dnf -y "${run_repo[@]}" install --allowerasing --setopt=install_weak_deps=False ffmpeg rpmfission-image-trust
after=$(rpm -qa --qf '%{name}\n' | sort -u)

removed=$(comm -23 <(echo "$before") <(echo "$after"))
echo "Removed: $(echo $removed)"
unexpected=$(grep -vE '^(ffmpeg-free|lib(av|sw|postproc)[a-z]*-free)$' <<< "$removed" || true)
if [ -n "$unexpected" ]; then
    echo "error: installing ffmpeg removed more than ffmpeg-free: $(echo $unexpected)" >&2
    exit 1
fi

# Nothing of the build left in /var, which an image does not update on a
# deployed system, or in /run (bootc container lint)
dnf clean all
rm -rf /var/cache/* /var/log/* /var/lib/dnf /run/dnf
