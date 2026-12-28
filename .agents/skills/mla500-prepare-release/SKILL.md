---
name: mla500-prepare-release
description: Prepare an mla500 release without publishing it - run CI on the tip of main and, if it passes, build and check the macOS arm64 .pkg installer on GitHub. Use when the maintainer asks to prepare a release or build release packages.
---

# Prepare a release

This publishes nothing. The [mla500-release skill](../mla500-release/SKILL.md) does, with the
package that is built here.

1. Fetch `origin/main` and record its full SHA. `version.txt` and `release-notes/vX.Y.Z.md` must be
   on it. If the notes are missing, write them first with the
   [mla500-release-notes skill](../mla500-release-notes/SKILL.md).
2. Start the **Prepare Release** workflow and find its run:

   ```sh
   gh workflow run prepare-release.yml --ref main
   gh run list --workflow prepare-release.yml --event workflow_dispatch --commit SHA --limit 1
   ```

   The run appears after a few seconds. If there is none for SHA, `main` has moved: begin again.
3. Wait with `gh run watch RUN_ID --exit-status`. The run checks the version and the notes, runs
   **Build and Test**, and only if that passes builds the package, installs it and starts `mla500`.
4. If it fails, read `gh run view RUN_ID --log-failed` and report the cause. Never go on with a
   failed run or with a package built elsewhere.
5. Download the package to a temporary folder and check it:

   ```sh
   gh run download RUN_ID --name mla500-macos-arm64 --dir DIR
   (cd DIR && shasum -a 256 -c SHA256SUMS.txt)
   ```

6. Report the version, SHA, run number and URL, and the package's name and size. GitHub keeps the
   package for 30 days. Publishing needs the run number.

For a local test, run `packaging/macos/build_pkg.sh` after a build. Never publish that package.
