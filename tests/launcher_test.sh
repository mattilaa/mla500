#!/bin/bash
# The launcher knows every option of mla500, with its default. usage: launcher_test.sh BUILD_DIR SOURCE_DIR
set -u
settings=$2/src/launcher/settings.mla
failed=0
fail() { echo "FAILED: $*"; failed=1; }
count=0
while read -r name line; do
    name=${name#--}
    case $name in help|version|list-audio-devices) continue ;; esac
    count=$((count + 1))
    row=$(grep -F "(\"$name\"," "$settings") || { fail "--$name is not in the launcher"; continue; }
    if [[ $line =~ \[default:\ ([^]]*)\] ]]; then
        default=${BASH_REMATCH[1]}
        # on is level 50.
        [ "$name" = drive-sound ] && default=50
        grep -qE "\"$default\", \"[a-z0-9]*\", \"[A-Za-z0-9]" <<< "$row" || fail "--$name: mla500 has the default $default"
    fi
done < <("$1/mla500" --help | grep -oE -- '--[a-z].*')
[ $count -gt 30 ] || fail "only $count options found"

dir=$(mktemp -d /tmp/mla500-test.XXXXXX)
trap 'rm -rf "$dir"' EXIT
printf 'rom=/a b.rom\nsync=60\n' > "$dir/game.mla500"
out=$(cd "$dir" && "$1/mla500launcher" --preset game.mla500 --df0 disk.adf --print)
[[ $out == *"/mla500 --rom '/a b.rom' --df0 "*"/disk.adf --filter smooth --sync 60 --audio-buffer 32" ]] || fail "print: $out"
"$1/mla500launcher" --preset "$1/CMakeCache.txt" --print 2>&1 | grep -q 'not an mla500 preset' || fail "wrong file"
"$1/mla500launcher" < /dev/null 2>&1 | grep -q 'needs a terminal' || fail "no terminal"
exit $failed
