#!/bin/bash
# Runs mla500 without a window and controls it with mla500cli.
# usage: cli_test.sh BUILD_DIR
set -u
dir=$(mktemp -d /tmp/mla500-test.XXXXXX)
socket=$dir/socket
# Not the list of CPU speeds of whoever runs this.
export MLA500_SETTINGS=$dir
"$1/mla500" --demo --headless --no-sound --socket "$socket" > "$dir/log" 2>&1 &
server=$!
trap 'kill $server 2>/dev/null; rm -rf "$dir"' EXIT

fail() { echo "FAILED: $*"; cat "$dir/log"; exit 1; }
cli() { "$1/mla500cli" --socket "$socket" "${@:2}" 2>&1; }
# expect TEXT COMMAND...: the output contains TEXT
expect() { local out; out=$(cli "$build" "${@:2}"); [[ $out == *"$1"* ]] || fail "${*:2}: got '$out', not '$1'"; }
works() { local out; out=$(cli "$build" "$@") || fail "$*: $out"; }
build=$1

for _ in $(seq 100); do
    [ -S "$socket" ] && break
    if ! kill -0 $server 2>/dev/null; then
        # Exit code 77 tells ctest that the test was skipped.
        grep -qi 'gpu\|metal' "$dir/log" && { echo "no GPU"; cat "$dir/log"; exit 77; }
        fail "mla500 ended"
    fi
    sleep 0.1
done
[ "$(stat -f %Lp "$socket")" = 600 ] || fail "others can use the socket"

mkfile -n 901120 "$dir/a disk.adf"
expect "df0: empty" status
works insert df0 "$dir/a disk.adf"
expect "df0: $dir/a disk.adf" status
expect "not an 880 KB ADF" insert df0 "$1/CMakeCache.txt"
expect "df0: $dir/a disk.adf" status
works eject df0
expect "df0 is empty" eject df0
expect "df1 is not connected" insert df1 "$dir/a disk.adf"
works connect df1
(cd "$dir" && "$(cd "$OLDPWD" && cd "$1" && pwd)/mla500cli" --socket "$socket" insert df1 "a disk.adf") || fail "relative path"
expect "a disk.adf" status
works disconnect df1
expect "df1: not connected" status
expect "built into" disconnect df0

works create "$dir/new.adf"
cmp -s "$dir/new.adf" "$dir/a disk.adf" || fail "a new disk is not empty"
expect "exists already" create "$dir/new.adf"
works create "$dir/saves.adf" "My Saves"
grep -q "My Saves" "$dir/saves.adf" || fail "the disk has no name"
[ "$(stat -f %z "$dir/saves.adf")" = 901120 ] || fail "size of a new disk"
expect "without : and /" create "$dir/other.adf" "a:b"
[ -e "$dir/other.adf" ] && fail "a disk with a bad name"
expect "use create FILE" create
expect "the drive is empty" protect df0 off
works insert df0 "$dir/saves.adf"
expect "saves.adf (write protected)" status
works protect df0 off
expect "saves.adf (writable)" status
expect "protect DRIVE on" protect df0 maybe
works protect df0 on
expect "saves.adf (write protected)" status
chmod a-w "$dir/saves.adf"
expect "the file is write protected" protect df0 off
works eject df0

works plug port1 joystick
expect "port1: joystick" status
works joystick port1 up fire
works joystick tap left
expect "unknown direction" joystick sideways
expect "no mouse" mouse click left
works plug port2 mouse
works mouse move 10 -10
works mouse click right
works unplug port2
expect "port2: nothing" status
expect "no joystick" joystick fire

works key ctrl+c
expect "unknown key" key nosuchkey
works type 'dir "df0:"\n'
works pause
expect "paused" status
works resume
works filter raw
expect "filter: raw" status
expect "scanlines" set glow 101
works set brightness 120
works set volume 50
works audio-devices
works audio-device system
works audio-copy off
expect "no output device" audio-copy "no such device"
expect "no output device" audio-device "no such device"
expect "from 0 to 100" set stereo 101
works channel 3 0
works cpu-speed 4
expect "cpu speed: 4" status
expect "1 to 8" cpu-speed 9
expect "with or without remember" cpu-speed 4 always
expect "df0 is empty" cpu-speed 4 remember
works cpu-speed auto
expect "cpu speed: 1 (auto)" status
# The first disk is the game; the next ones belong to it, until a reset.
works insert df0 "$dir/a disk.adf"
works cpu-speed 3 remember
expect "cpu speed: 3 (auto: a disk.adf)" status
printf x | dd of="$dir/new.adf" bs=1 seek=5000 conv=notrunc 2>/dev/null
works insert df0 "$dir/new.adf"
expect "cpu speed: 3 (auto: a disk.adf)" status
works reset
expect "cpu speed: 1 (auto)" status
expect "not in your list" cpu-speed forget
works insert df0 "$dir/a disk.adf"
works cpu-speed auto
expect "cpu speed: 3" status
works cpu-speed forget
works reset
expect "cpu speed: 1 (auto)" status
works eject df0
works reset
works cpu-speed 2
works insert df0 "$dir/a disk.adf"
works reset
expect "cpu speed: 2" status
works cpu-speed 1
works eject df0
expect "arrows: keys" status
works arrows on
expect "arrows: joystick" status
works arrows off
expect "arrows: keys" status
expect "arrows on or arrows off" arrows maybe
works blend off
works blend auto
expect "auto, on or off" blend maybe
works sync 60
works sync 50
expect "50 or sync 60" sync 55
works drive-sound off
works drive-sound on
works drive-sound 30
expect "on, off" drive-sound loud
expect "channel 0-3" channel 4 0
works screenshot "$dir/shot.png"
[ "$(head -c 4 "$dir/shot.png" | tail -c 3)" = PNG ] || fail "no screenshot"
expect "unknown command" dance

printf '# a script\nfilter sharp\ninsert df0 "%s"\nstatus\n' "$dir/a disk.adf" | cli "$build" > "$dir/out" || fail "script"
grep -q 'filter: sharp' "$dir/out" && grep -q 'a disk.adf' "$dir/out" || fail "script output"
printf 'dance\nfilter raw\n' | cli "$build" > /dev/null && fail "a script goes on after an error"
expect "filter: sharp" status

works reset
works power-cycle
works power-off
wait $server || fail "exit code"
[ -e "$socket" ] && fail "the socket is still there"
expect "no mla500 is listening" status

# A ROM that crashes when the left mouse button is down: wait for it, then make the stack
# pointer and an address odd. The machine must stay on and start again after a reset.
{ printf '\x00\x00\x10\x00\x00\xfc\x00\x08\x08\x39\x00\x06\x00\xbf\xe0\x01\x66\xf6'
  printf '\x2e\x7c\x00\x00\x00\x01\x4a\x79\x00\x00\x00\x01'; } > "$dir/crash.rom"
truncate -s 262144 "$dir/crash.rom" 2>/dev/null || dd if=/dev/zero of="$dir/crash.rom" bs=1 count=0 seek=262144 2>/dev/null
"$build/mla500" --rom "$dir/crash.rom" --headless --no-sound --socket "$socket" > "$dir/log" 2>&1 &
server=$!
for _ in $(seq 100); do [ -S "$socket" ] && break; sleep 0.1; done
sleep 0.3
expect "running" status
works mouse down left
sleep 0.3
expect "crashed" status
grep -q "The Amiga crashed" "$dir/log" || fail "no message about the crash"
works mouse up left
works reset
sleep 0.3
expect "running" status
works power-off
wait $server || fail "exit code after a crash"
echo "all commands work"
