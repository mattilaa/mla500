#!/bin/bash
# Copies the licences of the third-party work in the programs and the installer from the sources in
# subprojects/ to licenses/. Run it after a new version of mlang or SDL was built, look at the
# differences, and update THIRD_PARTY_NOTICES.md.
# usage: update_licenses.sh [--check]     --check only compares, and fails on a difference
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
mlang=$root/subprojects/mlang
sdl=$root/subprojects/sdl
new=$(mktemp -d "${TMPDIR:-/tmp}/mla500-licenses.XXXXXX")
trap 'rm -rf "$new"' EXIT
# part FILE FIRST LAST: the lines from the one with FIRST to the one with LAST
part() {
    awk -v first="$2" -v last="$3" 'index($0, first) { on = 1 } on { print } on && index($0, last) { done = 1; exit } END { exit !done }' "$1" ||
        { echo "update_licenses.sh: the licence in $1 has changed" >&2; exit 1; }
}

cp "$mlang/LICENSE" "$new/mlang.txt"
cp "$sdl/LICENSE.txt" "$new/SDL.txt"
cp "$sdl/src/hidapi/LICENSE-orig.txt" "$new/HIDAPI.txt"
cp "$sdl/src/video/yuv2rgb/LICENSE" "$new/yuv2rgb.txt"
part "$sdl/src/libm/e_exp.c" "Copyright (C) 1993" "is preserved" | sed 's/^ \* \{0,1\}//' > "$new/Sun-libm.txt"
part "$sdl/src/video/stb_image.h" "Copyright (c) 2017 Sean Barrett" "SOFTWARE." > "$new/stb_image.txt"
part "$sdl/src/video/miniz.h" "This is free and unencumbered" "unlicense.org/" | sed 's/^  //' > "$new/miniz.txt"
part "$sdl/src/stdlib/SDL_malloc.c" "This is a version (aka dlmalloc)" "dl@cs.oswego.edu" | sed 's/^  //' > "$new/dlmalloc.txt"

if [ "${1:-}" = --check ]; then
    diff -r "$root/licenses" "$new" || { echo "update_licenses.sh: licenses/ differs from the sources: run it without --check" >&2; exit 1; }
    echo "licenses/ matches the sources"
else
    mkdir -p "$root/licenses"
    rm -f "$root"/licenses/*.txt
    cp "$new"/*.txt "$root/licenses/"
fi
