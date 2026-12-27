# mla500
Amiga 500 emulator made in Mla(ng)

For macOS on Apple Silicon. It currently has the A500 memory map and a complete
68000 interpreter. There is no display, sound, disk or custom chip emulation yet, so it
cannot run Amiga software.

## Build

Requires CMake 3.24+, Ninja, Xcode command line tools and Homebrew libraries:

```sh
brew install cmake ninja llvm z3 zstd openssl
cmake -S . -B build -G Ninja
cmake --build build --parallel
```

The first build downloads [mlang](https://github.com/mattilaa/mlang) v0.4.8 into
`subprojects/mlang` and compiles it. An `mlang` already on your `PATH` is not used. It
also downloads 52 MB of CPU test vectors; turn that off with `-DMLA500_CPU_VECTORS=OFF`.

## Run

```sh
build/mla500 --rom kick.rom --trace 200
```

This resets the machine and prints the CPU state before each instruction. `--slow-ram`
adds 512 KB at `C00000`. Kickstart is copyrighted and not included: supply your own
256 KB or 512 KB image.

## Test

```sh
ctest --test-dir build --output-on-failure -j 12     # everything
ctest --test-dir build -L unit                       # memory map and CPU unit tests
build/m68k_vectors subprojects/m68000-tests/v1/ADD.w.json.bin 5
build/cpu_bench                                      # speed relative to an A500
```

The CPU is checked against
[SingleStepTests/m68000](https://github.com/SingleStepTests/m68000): 317,500 cases,
comparing registers, memory, cycle counts and every bus access in order. GitHub Actions
builds and tests every pull request and `main`.

## Layout

- `src/amiga/`: bus and memory map; register stubs for the CIAs and custom chips
- `src/m68k/`: 68000 state and exceptions, addressing modes, arithmetic, decoding
- `tests/`: unit tests, vector runner and benchmark
- `subprojects/`: downloaded dependencies (not committed)
