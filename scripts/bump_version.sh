#!/bin/bash
# Sets version.txt and src/version.mla to the version of the next release.
# usage: bump_version.sh [patch|minor|major|X.Y.Z]     (default: patch)
#
# patch, minor and major count on from the version in version.txt, which must have a release
# tag on GitHub. X.Y.Z changes the plan before a release; it must be above every tag.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
die() { echo "bump_version.sh: $*" >&2; exit 1; }

how=${1:-patch}
now=$(cat version.txt)
[[ $now =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]] || die "version.txt must hold X.Y.Z, not '$now'"
major=${BASH_REMATCH[1]} minor=${BASH_REMATCH[2]} patch=${BASH_REMATCH[3]}
tags=$(git ls-remote --tags --refs origin 'refs/tags/v*') || die "cannot read the tags of origin"
tags=$(sed 's|.*refs/tags/v||' <<< "$tags")

case $how in
    patch) next=$major.$minor.$((patch + 1)) ;;
    minor) next=$major.$((minor + 1)).0 ;;
    major) next=$((major + 1)).0.0 ;;
    *) [[ $how =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "use patch, minor, major or X.Y.Z"
       next=$how ;;
esac
if [ "$next" != "$how" ] && ! grep -qxF "$now" <<< "$tags"; then
    die "v$now has no tag on GitHub yet: release it first"
fi
newest=$(printf '%s\n%s\n' "$tags" "$next" | sort -V | tail -1)
if [ "$newest" != "$next" ] || grep -qxF "$next" <<< "$tags"; then
    die "$next is not above the released $newest"
fi
sed -i '' "s/return \"[^\"]*\"/return \"$next\"/" src/version.mla
echo "$next" > version.txt
echo "$now -> $next"
