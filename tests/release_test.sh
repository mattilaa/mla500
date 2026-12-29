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

# Changes that need no build.
only=$1/only_documents.sh
save clean
base=$(git rev-parse HEAD)
! "$only" "$base" || fail "no change"
mkdir -p .agents/skills/x licenses && echo a | tee README.md release-notes/v1.0.0.md .agents/skills/x/SKILL.md licenses/mlang.txt > /dev/null
save documents
"$only" "$base" || fail "only documents"
mkdir -p tests
for file in version.txt CMakeLists.txt tests/CMakeLists.txt tests/m68k_vectors.txt src/main.mla; do
    base=$(git rev-parse HEAD)
    echo 1.0.2 > "$file"
    save "$file"
    ! "$only" "$base" || fail "$file needs a build"
done
base=$(git rev-parse HEAD)
git mv src/version.mla release-notes/version.md
save moved
! "$only" "$base" || fail "a source file that moved needs a build"

# Publishing: a gh that knows one run and writes down which workflow is started.
mkdir "$dir/bin2"
cat > "$dir/bin2/gh" <<'GH'
#!/bin/bash
case "$1 $2" in
    "run view") cat "$GH_RUN" ;;
    "release view") [ -e "$GH_RUN.published" ] ;;
    "workflow run") echo "$*" >> "$GH_RUN.started" ;;
    *) exit 1 ;;
esac
GH
chmod +x "$dir/bin2/gh"
publish() { PATH="$dir/bin2:$PATH" GH_RUN="$dir/run" "$1/publish_release.sh" "${@:2}"; }
git clone -q "$dir/origin" "$dir/publish" && cd "$dir/publish" && git checkout -q -b main
mkdir release-notes && echo 2.0.0 > version.txt && echo "- New" > release-notes/v2.0.0.md
save release && git push -q origin main
commit=$(git rev-parse HEAD)
echo later > other && save later && git push -q origin main
expect "give the number" publish "$1" x
echo "Prepare Release|workflow_dispatch|failure|main|$commit" > "$dir/run"
expect "not a successful" publish "$1" 7
echo "Build and Test|push|success|main|$commit" > "$dir/run"
expect "not a successful" publish "$1" 7
[ -z "$(git ls-remote --tags origin v2.0.0)" ] || fail "a tag without a tested run"
echo "Prepare Release|workflow_dispatch|success|main|$commit" > "$dir/run"
expect "v2.0.0 is on $commit" publish "$1" 7
[ "$(git ls-remote origin 'refs/tags/v2.0.0^{}' | cut -f1)" = "$commit" ] || fail "the tag is not on the tested commit"
expect "v2.0.0 is on $commit" publish "$1" 7
[ "$(sort -u "$dir/run.started")" = "workflow run release.yml --ref main -f run_id=7" ] || fail "workflow: $(cat "$dir/run.started")"
echo "Prepare Release|workflow_dispatch|success|main|$(git rev-parse HEAD)" > "$dir/run"
expect "on another commit" publish "$1" 7
touch "$dir/run.published"
expect "already published" publish "$1" 7
cd "$dir/work" || exit 1

# Resolved issues, with a gh that answers from files.
mkdir "$dir/bin" "$dir/gh"
cat > "$dir/bin/gh" <<'GH'
#!/bin/bash
# gh pr|issue view NUMBER --json FIELDS --jq FILTER
[ -f "$GH_FILES/$1-$3" ] || { echo "no $1 $3" >&2; exit 1; }
exec jq -r "$7" "$GH_FILES/$1-$3"
GH
chmod +x "$dir/bin/gh"
export PATH="$dir/bin:$PATH" GH_FILES=$dir/gh
# pull NUMBER ISSUES: a merged pull request that closes ISSUES, like 1,2
pull() {
    echo "{\"closingIssuesReferences\":[$(sed -E 's/([0-9]+)/{"number":\1}/g' <<< "$2")]}" > "$GH_FILES/pr-$1"
    git checkout -q -b "b$1" && save "work $1" && git checkout -q main
    git merge -q --no-ff -m "Merge pull request #$1 from me/branch" "b$1"
}
issue() { echo "{\"number\":$1,\"title\":\"$2\",\"state\":\"$3\",\"stateReason\":\"$4\"}" > "$GH_FILES/issue-$1"; }
save four
issue 1 Old CLOSED COMPLETED
issue 2 Disks CLOSED COMPLETED
issue 3 Declined CLOSED NOT_PLANNED
issue 4 Again OPEN REOPENED
issue 12 Sound CLOSED COMPLETED
pull 20 1
git tag v1.0.0
pull 21 12,3
pull 22 ""
pull 23 2,4,12
tab=$(printf '\t')
[ "$("$1/resolved_issues.sh" v1.0.0)" = "#2${tab}Disks${tab}#23
#12${tab}Sound${tab}#21" ] || fail "resolved issues: $("$1/resolved_issues.sh" v1.0.0 2>&1)"
[ "$("$1/resolved_issues.sh")" = "$("$1/resolved_issues.sh" v1.0.0)" ] || fail "the previous tag"
rm "$GH_FILES/issue-2"
! "$1/resolved_issues.sh" > /dev/null 2>&1 || fail "an error of gh was ignored"
exit 0
