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
- floppy drives DF0 to DF3, reading 880 KB ADF images (write protected)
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

### Launcher

`build/mla500launcher` is a menu in the terminal with all these options. It starts `mla500` and
stays open. By default it uses the `smooth` filter and a 32 frame audio buffer.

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
or fail, so the default is 1. `mla500cli cpu-speed 4` changes it while the machine runs.
`--stats` prints the measured rates.

### Filters

`--filter` selects `crt` (a tube TV), `smooth` (staircases become diagonals), `sharp` (even
pixels at any size) or `raw`. The tube is adjusted with `--scanlines`, `--curvature`,
`--mask`, `--glow`, `--softness` and `--vignette`, each from 0 to 100, and `--brightness`
works with every filter:

```sh
build/mla500 --demo --scanlines 90 --mask 50 --curvature 0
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
- [mla500-release-notes](.agents/skills/mla500-release-notes/SKILL.md): write the notes since the
  previous release
- [mla500-prepare-release](.agents/skills/mla500-prepare-release/SKILL.md): run CI, then build the
  macOS package
- [mla500-release](.agents/skills/mla500-release/SKILL.md): tag and publish the prepared package
- [mla500-bump-version](.agents/skills/mla500-bump-version/SKILL.md): set the version of the next release

The release agent in `.claude/agents/` goes through the last four in that order, and asks the
maintainer before every push, merge and publication.

## Licences

mla500 is under the [MIT License](LICENSE). The programs contain parts of mlang (MIT), and the
installer includes SDL (zlib) with some code of others under similar terms: see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Releases

`version.txt` holds the version of the next release.

1. Merge `release-notes/vX.Y.Z.md` into `main`.
2. Run the **Prepare Release** workflow on `main`. It runs all tests, then builds an installer
   (`.pkg`) for Macs with Apple silicon and tries it.
3. Run the **Release** workflow with the number of that run. It tags the tested commit and publishes
   the same package.
4. Run `scripts/bump_version.sh` and merge the result.

`packaging/macos/build_pkg.sh` builds the installer locally. It installs into `/usr/local` and is not
signed.
