#!/bin/bash
# Prints the licences of everything in the installer, from the sources that were built.
# THIRD_PARTY_NOTICES.md is the overview. usage: licenses.sh SOURCE_DIR
set -euo pipefail
mlang=$1/subprojects/mlang
sdl=$1/subprojects/sdl
section() { printf '\n======== %s ========\n\n' "$1"; }
# part FILE FIRST LAST: the lines from the one with FIRST to the one with LAST
part() {
    local text
    text=$(awk -v first="$2" -v last="$3" 'index($0, first) { on = 1 } on { print } on && index($0, last) { done = 1; exit } END { exit !done }' "$1") ||
        { echo "licenses.sh: the licence in $1 has changed" >&2; exit 1; }
    printf '%s\n' "$text"
}

echo "mla500 is under the MIT License. It contains parts of these projects, under their own licences."
section "mlang"
cat "$mlang/LICENSE"
section "SDL"
cat "$sdl/LICENSE.txt"
section "HIDAPI, in SDL"
cat "$sdl/src/hidapi/LICENSE-orig.txt"
section "yuv2rgb, in SDL"
cat "$sdl/src/video/yuv2rgb/LICENSE"
section "Mathematics library of Sun Microsystems, in SDL"
part "$sdl/src/libm/e_exp.c" "Copyright (C) 1993" "is preserved"
section "stb_image, in SDL"
part "$sdl/src/video/stb_image.h" "ALTERNATIVE A - MIT License" "SOFTWARE."
