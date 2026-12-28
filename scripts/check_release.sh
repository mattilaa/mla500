#!/bin/bash
# Checks that the commit checked out here can be released, and prints its version.
# usage: check_release.sh
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
die() { echo "check_release.sh: $*" >&2; exit 1; }

version=$(cat version.txt)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version.txt must hold X.Y.Z, not '$version'"
grep -qF "return \"$version\";" src/version.mla || die "src/version.mla has another version than version.txt"

notes=release-notes/v$version.md
[ -f "$notes" ] || die "$notes is missing"
grep -qE '^- [^[:space:]]' "$notes" || die "$notes has no bulleted changes"
if grep -qiE 'claude|codex|co-authored-by|generated with' "$notes"; then
    die "$notes mentions an AI assistant"
fi

# A tag from an interrupted release of the same commit is fine.
tags=$(git ls-remote --tags origin "refs/tags/v$version" "refs/tags/v$version^{}") || die "cannot read the tags of origin"
if [ -n "$tags" ]; then
    # The last line is the commit of an annotated tag.
    tagged=$(tail -1 <<< "$tags" | cut -f1)
    [ "$tagged" = "$(git rev-parse HEAD)" ] || die "v$version is already released: bump version.txt first"
fi
echo "$version"
