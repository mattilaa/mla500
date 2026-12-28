#!/bin/bash
# Succeeds if the commits from BASE to HEAD change only documents: .md and .txt files. Three kinds
# of .txt file are not documents: version.txt, CMakeLists.txt and the list of CPU tests.
# usage: only_documents.sh BASE
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
# Without --no-renames a source file moved to release-notes/ would not show.
changed=$(git diff --no-renames --name-only "$1" HEAD --)
[ -n "$changed" ] || exit 1
! grep -qE '(^|/)(version|CMakeLists|m68k_vectors)\.txt$' <<< "$changed" || exit 1
! grep -qvE '\.(md|txt)$' <<< "$changed"
