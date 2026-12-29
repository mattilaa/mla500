#!/bin/bash
# Copies the licences of the third-party work in the programs and the installer from the sources in
# subprojects/ to licenses/. Run it after a new version of mlang was built, look at the
# differences, and update THIRD_PARTY_NOTICES.md.
# usage: update_licenses.sh [--check]     --check only compares, and fails on a difference
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
mlang=$root/subprojects/mlang
new=$(mktemp -d "${TMPDIR:-/tmp}/mla500-licenses.XXXXXX")
trap 'rm -rf "$new"' EXIT

cp "$mlang/LICENSE" "$new/mlang.txt"

if [ "${1:-}" = --check ]; then
    diff -r "$root/licenses" "$new" || { echo "update_licenses.sh: licenses/ differs from the sources: run it without --check" >&2; exit 1; }
    echo "licenses/ matches the sources"
else
    mkdir -p "$root/licenses"
    rm -f "$root"/licenses/*.txt
    cp "$new"/*.txt "$root/licenses/"
fi
