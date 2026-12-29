# mla500
Amiga 500 emulator made in Mla(ng)

For macOS on Apple Silicon. Implemented so far:

- complete 68000 interpreter with cycle and bus timing
- A500 memory map with 512 KB of chip RAM, a 512 KB memory expansion and Kickstart ROM
- both CIAs: timers, event counters and interrupts
- interrupt controller, PAL raster beam, and CPU waits for DMA
- copper and bitplane display: low and high resolution, interlace, HAM, half-brite and
  dual playfield
- blitter: copies, logic, shifts, fills and lines, sharing the bus with the CPU
- sprites with attached pairs, priorities and collisions
- mouse, keyboard, and a joystick from a game controller or the arrow keys
- floppy drives DF0 to DF3, reading and writing 880 KB ADF images
- `mla500cli`, which changes disks, plugs in joysticks and so on while the machine runs
- Paula's four sound channels, with DMA, modulation and the LED filter, played through the Core
  Audio HAL about 10 to 15 ms after they are made
- a window locked to the display's refresh, with a tube TV filter

Kickstart 1.3 boots AmigaDOS disks.

## Build

Requires CMake 3.24+, Ninja, Xcode command line tools and Homebrew libraries:

```sh
brew install cmake ninja llvm z3 zstd openssl
cmake -S . -B build -G Ninja
cmake --build build --parallel
```

The first build downloads [mlang](https://github.com/mattilaa/mlang) v0.4.8 into
`subprojects/mlang` and compiles it. An `mlang` already on your `PATH` is not used. The
same goes for [SDL](https://github.com/libsdl-org/SDL) 3.4.22. It also downloads 52 MB of CPU test vectors; turn that off with `-DMLA500_CPU_VECTORS=OFF`.

## Run

```sh
build/mla500 --demo                 # built-in scrolling picture, no ROM needed
build/mla500 --rom roms/kick.rom --df0 adfs/disk.adf
build/mla500 --help                 # all options
```

Kickstart is copyrighted and not included: supply your own 256 KB or 512 KB image. Git
ignores `roms/` and `adfs/`. Many games need the memory expansion; `--no-slow-ram` leaves it out.

Games on several disks ask for the next one. Change it then, and not while a game loads: many run
whatever they read, and crash with the wrong disk. After a crash the window stays open, and left
Cmd+R starts the Amiga again.

```sh
build/mla500cli insert df0 adfs/disk2.adf
```

`--df1` to `--df3` connect external drives with a disk, and `--drives 2` connects an empty one. An
ADF file dropped on the window goes into DF0.

### Saving to disks

Every disk is write protected at first, so that a game cannot change your images by accident. Open the
protection of a drive to save games or copy files:

```sh
build/mla500cli create adfs/saves.adf Saves    # a new disk, formatted for AmigaDOS
build/mla500cli insert df1 adfs/saves.adf
build/mla500cli protect df1 off                # the Amiga may write; on protects it again
```

`create` without a name makes an empty disk, for games that format their own. It never overwrites a
file. `--write-df0` to `--write-df3` allow writing from the start, for the disk given with `--df0` to
`--df3`; the launcher has the same settings. A disk that is inserted later is protected again.

Changes are in the ADF file about a second after the drive stops writing, and at the latest when the
disk is taken out or `mla500` quits. The new contents replace the file in one step, so it is never half
written. If the file cannot be saved, `mla500` says so and keeps trying. An ADF file holds only disks in
AmigaDOS format: `mla500` warns if a game writes something else, which is lost. A file without write
permission stays protected.

### Launcher

`build/mla500launcher` is a menu in the terminal with all these options. It starts `mla500`, stays open,
and comes back to the front when the game ends. By default it uses a 32 frame audio buffer.

```sh
build/mla500launcher
build/mla500launcher --preset adfs/game.mla500
```

| Keys | Action |
| --- | --- |
| j, k, arrows | move |
| h, l | close and open a group |
| Space, Enter | change the value, choose a file or open a dialog |
| -, + | step through values |
| Delete | take the disk out, clear the value |
| r, x | run the game, stop it |
| o, s | open or save a preset |
| q | quit; a running game goes on |

`--make-preset` turns a command that works well into a preset, instead of starting the machine:

```sh
build/mla500 --rom roms/kick.rom --df0 adfs/game.adf --cpu-speed 4 --fullscreen --make-preset adfs/game.mla500
```

`mla500launcher --make-preset` takes the same options and does the same. Options that are not in the
command get the values that `mla500` uses. An existing preset is replaced.

A preset (`.mla500`) is a text file with all settings of a game. The launcher suggests the name and
folder of the disk in DF0, and Git ignores these files. In the dialogs, Tab moves between the path,
the folders, the files and the OK and Cancel buttons. `mla500cli` works with the running game as usual.

### Keys, mouse and joystick

Click in the window to use the mouse, which is in port 1. A game controller is the joystick in
port 2. These combinations with the **left** Command key are for the emulator:

| Keys | Action |
| --- | --- |
| Cmd-F | full screen |
| Cmd-T | next filter |
| Cmd-G | release or capture the mouse |
| Cmd-J | use the arrow keys as the joystick, with right Alt or right Ctrl to fire (also `--arrows`, and `mla500cli arrows on`) |
| Cmd-R | reset |

Right Command is the right Amiga key, F11 the left Amiga key and F12 is Help. Other keys are in
the same place as on the Amiga keyboard. `--mouse-speed` takes 10 to 400.

### Remote control

`mla500` listens for commands from `mla500cli`, which does what hands do to a real A500:

```sh
build/mla500cli status
build/mla500cli insert df0 adfs/disk2.adf
build/mla500cli eject df0
build/mla500cli plug port1 joystick
build/mla500cli unplug port1
build/mla500cli joystick right fire      # held until: joystick release
build/mla500cli type 'dir df0:\n'
build/mla500cli key lamiga+m
build/mla500cli reset
build/mla500cli help                     # all commands
```

Without a command it reads commands from standard input, typed or from a script. The connection
is a socket file that only your user can open, so nothing is reachable from the network.
`--headless` runs `mla500` without a window. To run two at once, give each its own `--socket PATH`,
for both programs.

### Sound

- `--volume 0-100`, and `--stereo 0-100`: 100 separates left and right completely, as an A500
  does, 0 is mono, and 70 is the default. `--no-sound` turns sound off.
- `--audio-buffer FRAMES` sets the hardware buffer: 64 frames (1.3 ms) unless changed. Smaller
  means less delay, larger is safer on a busy computer.
- `--list-audio-devices` lists the sound outputs, and `--audio-device NAME` uses one instead of the
  system's. Part of the name is enough, or its number. While the machine runs, use
  `mla500cli audio-devices` and `audio-device NAME`; `audio-device system` goes back.
- `mla500cli set volume 50`, `set stereo 100` and `channel 2 0` (silences one of the channels
  0 to 3) work while the machine runs.
- You can hear the floppy drives: every head step, the motor, and disks going in and out.
  `--drive-sound off`, or `mla500cli drive-sound off` while it runs, makes them silent; a number
  from 0 to 100 sets their level. `on` is 50.
- With `--sync 60`, sound is 20% faster and higher, so that music and samples stay in step.
  `--true-pitch` keeps the pitch, but then long samples, like the drum loops of Xenon 2, are cut
  short.
- `--stats` shows how much sound is waiting, whether there were gaps, and how far the pitch moved
  in the last second, in hundredths of a semitone.

A four-channel processor written in mlang mixes Paula's channels inside the HAL callback of
`std::audio`. The machine runs on its own thread in steps of a millisecond, by the clock, so its
sound is made just before it is needed and goes on when the display stalls.

### Recording a game

[BlackHole](https://github.com/ExistentialAudio/BlackHole) passes the sound to a recorder:

```sh
build/mla500 --rom roms/kick.rom --df0 adfs/disk.adf --audio-device speakers --audio-copy blackhole
```

Then choose BlackHole as the microphone in the recorder. `--audio-copy` plays the same sound to a
second output, so you hear the game too. `--volume` changes only what you hear; the copy stays at
full volume. `mla500cli audio-copy NAME` and `audio-copy off` work while the machine runs.

### Motion

- `--sync 50` (default) runs games at their original speed. A display that is set to 50 or 100
  Hz shows every Amiga frame for the same time, so scrolling is perfectly even; with
  `--fullscreen` the display switches to 50 Hz by itself if it can. At other rates below
  100 Hz neighbouring frames are blended. Faster displays show the nearest frame instead, because
  blending makes scrolling patterns flicker there; `--blend on` or `off` overrides this.
- `--sync 60` runs everything at 60 frames a second, 20% faster than a PAL machine, and is
  perfectly even on a 60 or 120 Hz display. It suits games made for US machines.

`mla500cli sync 50` and `sync 60` change the speed while the machine runs.

Some games draw more than an A500 can finish in time, and then stutter as on the real machine.
`--cpu-speed 4` makes the processor and the blitter four times faster (1 to 8), as an accelerator
board would. The game itself keeps its speed if it counts frames, but older games may run too fast
or fail. `mla500cli cpu-speed 4` changes it while the machine runs.

The default is `--cpu-speed auto`: `mla500` recognises the disk in DF0 when the machine starts or is
reset, and uses the speed that is known for its game, or else 1. So far it knows only Amiga Boulder Dash
(1993). Add others to your own list:

```sh
build/mla500cli cpu-speed 4 remember    # for the game in DF0, from now on
build/mla500cli cpu-speed forget        # take it out of the list again
build/mla500cli cpu-speed auto          # back to the known speed after trying others
```

A game is recognised by its largest program, so saving to its disk does not matter. Other versions of a
game may need an entry of their own. The list is
`~/Library/Application Support/mla500/cpu-speeds`, or in the folder that the environment variable
`MLA500_SETTINGS` names. `mla500cli status` shows the speed and the game it was chosen for.
`--stats` prints the measured rates.

### Filters

`--filter` selects `smooth` (staircases become diagonals, the default), `crt` (a tube TV), `sharp` (even
pixels at any size) or `raw`. The tube is adjusted with `--scanlines`, `--curvature`,
`--mask`, `--glow`, `--softness` and `--vignette`, each from 0 to 100, and `--brightness`
works with every filter:

```sh
build/mla500 --demo --filter crt --scanlines 90 --mask 50 --curvature 0
```

`--screenshot FILE` writes a PNG of a frame without opening a window.

## Test

```sh
ctest --test-dir build --output-on-failure -j 12     # everything
ctest --test-dir build -L unit                       # unit tests
build/m68k_vectors subprojects/m68000-tests/v1/ADD.w.json.bin 5
build/cpu_bench                                      # speed relative to an A500
```

The CPU is checked against
[SingleStepTests/m68000](https://github.com/SingleStepTests/m68000): 317,500 cases,
comparing registers, memory, cycle counts and every bus access in order. GitHub Actions
builds and tests every pull request and `main`.

## Layout

- `src/amiga/`: bus, memory map and master clock; CIAs; custom chips; blitter;
  sprites; floppy drive; input devices
- `src/m68k/`: 68000 state and exceptions, addressing modes, arithmetic, decoding
- `src/video/`: window, Metal filter shader and frame pacing
- `src/mac/`: the window with Apple's frameworks, in Swift with C functions for mlang. `--metal` tries it
  instead of SDL; it cannot read game controllers yet
- `src/audio/`: the four-channel processor and the sound output
- `src/control/`: commands, and the socket between the two programs
- `src/main.mla`, `src/emulator.mla`: `mla500` options and main loop; `src/cli.mla`: `mla500cli`
- `src/launcher.mla`, `src/launcher/`: `mla500launcher`; its dialogs come from mlang's `tui` module
- `src/demo.mla`: the built-in demo
- `tests/`: unit tests, vector runner and benchmark
- `subprojects/`: downloaded dependencies (not committed)

## Contributing

[AGENTS.md](AGENTS.md) has the development rules. The workflows for coding agents, which also
describe the process for people, are in `.agents/skills/`:

- [mla500-commit](.agents/skills/mla500-commit/SKILL.md): commit with a bulleted list of changes
- [mla500-merge](.agents/skills/mla500-merge/SKILL.md): merge a branch into `main` after CI passes,
  without making a release
- [mla500-issue](.agents/skills/mla500-issue/SKILL.md): create, resolve or decline a GitHub issue
- [mla500-release-notes](.agents/skills/mla500-release-notes/SKILL.md): write the notes since the
  previous release
- [mla500-prepare-release](.agents/skills/mla500-prepare-release/SKILL.md): run CI, then build the
  macOS package
- [mla500-release](.agents/skills/mla500-release/SKILL.md): tag and publish the prepared package
- [mla500-bump-version](.agents/skills/mla500-bump-version/SKILL.md): set the version of the next release

The last four belong to [Releases](#releases).

Wishes and bugs are GitHub issues: see [Issues](#issues).

## Licences

mla500 is under the [MIT License](LICENSE). The programs contain parts of mlang (MIT), and the
installer includes SDL (zlib) with some code of others under similar terms: see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Issues

[Issues](https://github.com/mattilaa/mla500/issues) hold what should be added or fixed. How an issue
ends decides whether the release notes mention it:

| Outcome | How | Release notes |
| --- | --- | --- |
| resolved | a pull request with the line `Closes #N` is merged | listed, with `(#N)` |
| declined | closed as "not planned" | left out |

The commands need [`gh`](https://cli.github.com), signed in with `gh auth login`. The example is
issue 17; use the number of yours.

**1. Look for an existing one**, also among the closed ones:

```sh
gh issue list --state all --search "write disk"
```

**2. Describe it** in a file, for example `/tmp/issue.md`. Leave out what does not apply:

```md
## Now
What happens today. For a bug: the steps, what you expected, the options you used and the
output of `mla500 --version`.

## Wanted
What should be possible, with the options or commands.

## Done when
- [ ] A result that can be checked
- [ ] Tests and the README cover it

## To decide
- An open question, and what you recommend
```

Never attach Kickstart ROMs or disk images of games.

**3. Create it**, with the label `enhancement`, `bug` or `documentation`. This prints its address,
which ends with the number:

```sh
gh issue create --title "Write to ADF disks" --label enhancement --body-file /tmp/issue.md
```

On GitHub, the same is **Issues**, **New issue**.

**4. Resolve it** on a branch of its own. The line `Closes #17` in the pull request links the two:

```sh
git switch main && git pull
git switch -c issue-17-write-disks
# make the changes, test and commit them
git push -u origin issue-17-write-disks
gh pr create --title "Write to ADF disks" --body "- Save disk writes to the ADF file

Closes #17"
gh pr checks --watch                             # wait until it passes
gh pr merge --merge --admin
```

Merging closes the issue. Do not close it by hand as completed: the release notes would miss it. Write
`Part of #17` instead if the pull request does not finish it.

**Or decline it**, with the reason:

```sh
gh issue close 17 --reason "not planned" --comment "Why not"
```

**5. See what the next release resolves:**

```sh
git switch main && git pull
scripts/resolved_issues.sh
```

The issue agent in `.claude/agents/` does all this too. Ask it to "create an issue for ...", "work on
issue 17" or "decline issue 17". It asks you before every push, pull request and merge.

## Releases

### How it works

`version.txt` always holds the version of the **next** release. `src/version.mla` holds the same, and
`mla500 --version` prints it: it is built into the program, and a test compares the two. A release
goes through four steps:

| Step | What happens | Result |
| --- | --- | --- |
| 1. Notes | the changes since the previous release are written down | `release-notes/vX.Y.Z.md` on `main` |
| 2. Prepare | GitHub tests `main` and, only if that passes, builds the installer and tries it | a tested `.pkg`, not public yet |
| 3. Release | `scripts/publish_release.sh` tags the tested commit, and GitHub publishes that same `.pkg` | tag `vX.Y.Z` and a GitHub release |
| 4. Next version | `version.txt` moves on | ready for the next release |

Steps 2 and 3 are the workflows **Prepare Release** and **Release**. Both are started by hand, so
merging to `main` never makes a release. Nothing is built again in step 3: what was tested is what
gets published.

### Make a release

Only the owner of the repository can do this: GitHub refuses changes of `main` and of tags by anyone
else, and the workflows stop for them. `--admin` in the merge commands uses the owner's right. It also
skips the check for CI, so merge only after CI has passed. You need [`gh`](https://cli.github.com), signed
in with `gh auth login`. The example releases 0.1.0.

**1. Write the notes.** Check the version, and what has changed since the last tag:

```sh
git switch main && git pull
cat version.txt                                  # 0.1.0
git log --no-merges --oneline v0.0.9..main       # leave out v0.0.9.. for the first release
scripts/resolved_issues.sh v0.0.9                # resolved issues; put their numbers in the notes
```

If the version does not fit the changes, set another one, for example
`scripts/bump_version.sh 0.2.0`. Fixes only: raise the last number. New features: raise the middle one.

Write `release-notes/v0.1.0.md` with one `- ` bullet per change, and get it into `main`:

```sh
git switch -c release-notes/v0.1.0
git add release-notes version.txt src/version.mla
git commit -m "Add the release notes of 0.1.0" -m "- List the changes since the previous release"
scripts/check_release.sh                         # prints 0.1.0, or what is missing
git push -u origin release-notes/v0.1.0
gh pr create --fill
gh pr checks --watch                             # wait until it passes
gh pr merge --merge --admin
```

This check takes seconds: changes of only `.md` and `.txt` files are not built and tested, except
`version.txt`, `CMakeLists.txt` and the list of CPU tests. Prepare Release always tests everything.

**2. Prepare.** This publishes nothing and can be repeated:

```sh
gh workflow run prepare-release.yml --ref main
gh run list --workflow prepare-release.yml --limit 1        # shows the run number (ID)
gh run watch RUN_ID --exit-status
```

To try the installer before it is public, download it. GitHub keeps it for 30 days:

```sh
gh run download RUN_ID --name mla500-macos-arm64 --dir /tmp/mla500-0.1.0
open /tmp/mla500-0.1.0/mla500-0.1.0-macos-arm64.pkg
```

**3. Release.** This makes the release public. Use the run number of step 2:

```sh
scripts/publish_release.sh RUN_ID
gh run list --workflow release.yml --limit 1
gh run watch RELEASE_RUN_ID --exit-status
gh release view v0.1.0 --web
```

**4. Set the next version.** The script refuses until the tag of step 3 is on GitHub:

```sh
git switch main && git pull
git switch -c bump/next-version
scripts/bump_version.sh                          # 0.1.0 -> 0.1.1; or: minor, major
git commit -am "Set the next version to 0.1.1" -m "- Update version.txt and src/version.mla"
git push -u origin bump/next-version
gh pr create --fill
gh pr checks --watch
gh pr merge --merge --admin
```

GitHub needs a few seconds to start a run. If `gh pr checks` finds no checks, or `gh run list` shows
an older run, wait a moment and repeat the command.

Prepare Release can also be started on GitHub: **Actions**, **Prepare Release**, **Run workflow**. The
run number is the last part of the address of a run. Release needs the tag, so use the script for it.

### With the release agent

The release agent in `.claude/agents/` does the same. Ask it to "prepare a release" or "make a
release". It asks you before every push, merge and publication, and continues where a release
stopped.

### If something goes wrong

| Problem | What to do |
| --- | --- |
| Prepare Release says that notes are missing or the version is already released | finish step 1, or step 4 of the last release |
| A test or the package fails | fix it on a branch, merge that, and repeat step 2 |
| `main` has moved since step 2 | the release has the older, tested commit; repeat step 2 to include the rest |
| Release stops halfway | run `scripts/publish_release.sh` again with the same run number; a tag that it made already is used again |
| A published release has a bug | do not change it or its tag: fix the bug and release the next version |

The installer needs an Apple silicon Mac with macOS 26 or later. It installs into `/usr/local` and is
not signed, so macOS may block it at first: allow it under **System Settings > Privacy & Security**.
`packaging/macos/build_pkg.sh` builds one locally for testing.
