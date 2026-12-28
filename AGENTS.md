# mla500 development

Amiga 500 emulator for macOS on Apple Silicon, written in mlang and built with CMake. See
[README.md](README.md) for build, run and test commands and the source layout.

- Use the [mla500-commit skill](.agents/skills/mla500-commit/SKILL.md) for every commit: a
  concise subject, then a bulleted list of the changes. Never mention Claude or any other AI
  assistant in commit messages or pull requests, including `Co-Authored-By` trailers.
- Use the [mla500-merge skill](.agents/skills/mla500-merge/SKILL.md) to merge a branch into
  `main` when the maintainer asks. Merging never makes a release.
- Use the [mla500-issue skill](.agents/skills/mla500-issue/SKILL.md) for GitHub issues. A pull request
  that finishes one says `Closes #N`. Only the maintainer declines an issue.
- Release only when the maintainer asks, in this order:
  [notes](.agents/skills/mla500-release-notes/SKILL.md),
  [prepare](.agents/skills/mla500-prepare-release/SKILL.md),
  [release](.agents/skills/mla500-release/SKILL.md),
  [next version](.agents/skills/mla500-bump-version/SKILL.md). Ask the maintainer before every push,
  merge and publication on the way.
- `version.txt` and `src/version.mla` hold the version of the next release. Change them only with
  `scripts/bump_version.sh`.
- Build with the mlang release pinned in `subprojects/CMakeLists.txt`, not one from `PATH`.
- Run the full `ctest` suite after changing the CPU or bus. Do not skip or excuse vector
  cases without documenting why.
- Keep 68000 bus accesses in hardware order, through the `Cpu` access methods: cycle counts
  and custom chip timing depend on it.
- Put frequently called helpers in `impl` blocks. mlang 0.4.8 gives every free `fn` an
  exception frame (`malloc` and `setjmp`), which made the emulator about ten times slower.
- Code called from `Mixer::process` runs on the Core Audio thread. It must not allocate, lock or
  print, so it may only use `impl` methods and the atomic intrinsics, not `std::thread` functions.
- `Machine::work` runs the machine and feeds the sound on a second thread. Everything else that
  touches the machine must hold `worker`'s lock, and only briefly, or sound gets gaps. Never wait
  for the display while holding it.
- Keep large arrays out of structs: `Custom` and `Bus` are passed around by value, and mlang 0.4.8
  took minutes to compile a 6250-word one. Allocate a buffer with `alloc_bytes` instead.
- Never commit Kickstart ROMs or other copyrighted Amiga software.
