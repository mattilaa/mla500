#!/bin/bash
# Publishes the release that a successful Prepare Release run tested: tags that commit and starts the
# Release workflow. Only the owner of the repository can make tags, so no workflow does it.
# Safe to run again if it stopped halfway.
# usage: publish_release.sh RUN_ID
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
die() { echo "publish_release.sh: $*" >&2; exit 1; }

run_id=${1:-}
[[ $run_id =~ ^[0-9]+$ ]] || die "give the number of a Prepare Release run"
run=$(gh run view "$run_id" --json workflowName,event,conclusion,headBranch,headSha \
    --jq '[.workflowName, .event, .conclusion, .headBranch, .headSha] | join("|")')
[[ $run == "Prepare Release|workflow_dispatch|success|main|"* ]] ||
    die "run $run_id is not a successful Prepare Release run on main: $run"
commit=${run##*|}
git fetch -q origin main
git merge-base --is-ancestor "$commit" origin/main || die "$commit is not on main"
version=$(git show "$commit:version.txt")
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version.txt must hold X.Y.Z, not '$version'"
tag=v$version
git cat-file -e "$commit:release-notes/$tag.md" 2> /dev/null || die "release-notes/$tag.md is missing"
if gh release view "$tag" > /dev/null 2>&1; then
    die "mla500 $version is already published"
fi

tags=$(git ls-remote --tags origin "refs/tags/$tag" "refs/tags/$tag^{}") || die "cannot read the tags of origin"
if [ -z "$tags" ]; then
    # -f: a push that failed before may have left the tag here.
    git tag -f -a "$tag" -m "mla500 $version" "$commit" > /dev/null
    git push -q origin "refs/tags/$tag"
elif [ "$(tail -1 <<< "$tags" | cut -f1)" != "$commit" ]; then
    die "$tag is on another commit already"
fi
gh workflow run release.yml --ref main -f run_id="$run_id"
echo "$tag is on $commit. The Release workflow publishes it now."
