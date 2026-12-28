#!/bin/bash
# Tests the release scripts in a repository of their own. usage: release_test.sh SCRIPTS_DIR
set -u
dir=$(mktemp -d /tmp/mla500-test.XXXXXX)
trap 'rm -rf "$dir"' EXIT
fail() { echo "FAILED: $*"; exit 1; }
# expect TEXT COMMAND...: the output contains TEXT
expect() { local out; out=$("${@:2}" 2>&1); [[ $out == *"$1"* ]] || fail "${*:2}: got '$out', not '$1'"; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
git init -q --bare "$dir/origin" && git init -q -b main "$dir/work" && cd "$dir/work" || exit 1
git remote add origin "$dir/origin"
save() { git add -A && git commit -q --allow-empty -m "$1"; }
bump=$1/bump_version.sh check=$1/check_release.sh

cp "$1/../src/version.mla" "$dir/version.mla"
# versions X.Y.Z: set both files
versions() { mkdir -p src; sed "s/return .*/return \"$1\";/" "$dir/version.mla" > src/version.mla; echo "$1" > version.txt; }
versions 0.1.0
save one
expect "release it first" "$bump"
expect "v0.1.0.md is missing" "$check"
mkdir release-notes
echo "Nothing" > release-notes/v0.1.0.md
expect "no bulleted changes" "$check"
printf -- '- A picture\n' > release-notes/v0.1.0.md
save two
[ "$("$check")" = 0.1.0 ] || fail "check"
git tag -a v0.1.0 -m x && git push -q origin v0.1.0
[ "$("$check")" = 0.1.0 ] || fail "a tag on the same commit"
save three
expect "already released" "$check"
expect "0.1.0 -> 0.1.1" "$bump"
expect "release it first" "$bump" minor
expect "0.1.1 -> 0.2.0" "$bump" 0.2.0
expect "not above" "$bump" 0.1.0
expect "not above" "$bump" 0.0.9
expect "use patch" "$bump" big
git tag v0.10.0 && git push -q origin v0.10.0
expect "not above the released 0.10.0" "$bump" 0.9.0
versions 0.10.0
expect "0.10.0 -> 0.11.0" "$bump" minor
versions 0.10.0
expect "0.10.0 -> 1.0.0" "$bump" major
[ "$(cat version.txt)" = 1.0.0 ] || fail "version.txt"
grep -qF 'return "1.0.0";' src/version.mla || fail "version.mla"
echo 1.0.1 > version.txt
expect "another version" "$check"
exit 0
