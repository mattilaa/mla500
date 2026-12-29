#!/bin/bash
# The launcher knows every option of mla500, with its default. usage: launcher_test.sh BUILD_DIR SOURCE_DIR
set -u
settings=$2/src/launcher/settings.mla
failed=0
fail() { echo "FAILED: $*"; failed=1; }
count=0
while read -r name line; do
    name=${name#--}
    case $name in help|version|list-audio-devices|make-preset) continue ;; esac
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
[[ $out == *"/mla500 --rom '/a b.rom' --df0 "*"/disk.adf --sync 60 --audio-buffer 32" ]] || fail "print: $out"
"$1/mla500launcher" --preset "$1/CMakeCache.txt" --print 2>&1 | grep -q 'not an mla500 preset' || fail "wrong file"

# A preset from a command line starts the same command.
mkfile -n 262144 "$dir/k.rom"; mkfile -n 901120 "$dir/a disk.adf"
preset() { (cd "$dir" && "$1/mla500" --rom k.rom --df0 "a disk.adf" "${@:2}" 2>&1); }
out=$(preset "$1" --write-df0 --fullscreen --cpu-speed 4 --drive-sound off --filter crt --mask 5 --make-preset adf)
[ "$out" = "wrote adf.mla500" ] || fail "make-preset: $out"
out=$(cd / && "$1/mla500launcher" --preset "$dir/adf.mla500" --print)
[[ $out == *"/a disk.adf' --write-df0 --filter crt --fullscreen --drive-sound 0 --cpu-speed 4 --mask 5" ]] || fail "launcher: $out"
[[ $out == *"--rom /"*"/k.rom --df0 '/"* ]] || fail "whole paths: $out"
[ "$(preset "$1" --make-preset adf.mla500)" = "replaced adf.mla500" ] || fail "replace a preset"
out=$("$1/mla500launcher" --preset "$dir/adf.mla500" --print)
[[ $out == *"/a disk.adf'" ]] || fail "defaults of mla500: $out"
(cd "$dir" && "$1/mla500launcher" --rom k.rom --df0 "a disk.adf" --cpu-speed 4 --fullscreen --make-preset one > out) || fail "launcher --make-preset"
[ "$(cat "$dir/out")" = "wrote one.mla500" ] || fail "launcher: $(cat "$dir/out")"
preset "$1" --cpu-speed 4 --fullscreen --make-preset two > /dev/null
cmp "$dir/one.mla500" "$dir/two.mla500" || fail "the programs make different presets"
"$1/mla500launcher" --rom "$dir/k.rom" --sync 55 --make-preset "$dir/bad" > /dev/null 2>&1 && fail "launcher: wrong option"
echo keep > "$dir/other.mla500"
[[ $(preset "$1" --make-preset other) == *"is not a preset"* ]] || fail "overwrites another file"
[ "$(cat "$dir/other.mla500")" = keep ] || fail "the other file changed"
preset "$1" --sync 55 --make-preset bad > /dev/null && fail "wrong option"
preset "$1" --df1 missing.adf --make-preset bad > /dev/null && fail "missing disk"
[ -e "$dir/bad.mla500" ] && fail "a preset with wrong options"

# After a game the launcher comes back to the front, and says nothing unless mla500 failed.
mkdir "$dir/bin"
cp "$1/mla500launcher" "$dir/bin/"
printf '#!/bin/sh\necho "$@" >> "%s/opened"\n' "$dir" > "$dir/bin/open"
printf '#!/bin/sh\nsleep 0.3\n[ ! -e "%s/broken" ] || { echo "no such thing"; exit 1; }\n' "$dir" > "$dir/bin/mla500"
chmod +x "$dir/bin/open" "$dir/bin/mla500"
# play: open the preset, run the game, and quit. Prints what was on the screen.
play() {
    PATH="$dir/bin:$PATH" __CFBundleIdentifier=test.terminal TERM=xterm-256color /usr/bin/expect -c "
        set timeout 10; set stty_init {rows 40 cols 120}
        spawn $dir/bin/mla500launcher --preset $dir/adf.mla500
        expect Launch; send r; expect {started}; expect -timeout 2 {no such thing}; send q; expect eof"
}
screen=$(play)
# The launcher does not wait for open.
for _ in {1..50}; do [ -s "$dir/opened" ] && break; sleep 0.1; done
[ "$(cat "$dir/opened" 2>/dev/null)" = "-b test.terminal" ] || fail "the launcher did not come back"
[[ $screen == *started* && $screen != *"game ended"* ]] || fail "message after a game"
touch "$dir/broken"
[[ $(play) == *"no such thing"* ]] || fail "no reason for a failure"
"$1/mla500launcher" < /dev/null 2>&1 | grep -q 'needs a terminal' || fail "no terminal"
exit $failed
