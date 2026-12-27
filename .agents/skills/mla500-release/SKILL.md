---
name: mla500-release
description: Prepare and publish an mla500 patch (X.Y.Z+1, fixes only) or release (new minor or major version) as a version bump pull request, tag and GitHub release. Use only when the maintainer explicitly asks for a patch, release or version bump, not after ordinary changes.
---

# Patch or release mla500

Choose the version from the request:

- **Patch**: `X.Y.Z` to `X.Y.(Z+1)`. Fixes only, no new features.
- **Release**: `X.(Y+1).0` for new features, or `(X+1).0.0` when the maintainer asks for a major version.

If a patch was requested but `git log vPREVIOUS..origin/main` contains new features, ask
before continuing. With no earlier tag, use the whole history and ask which version to use.

A request to prepare ends with the pull request in step 3. A request to publish covers
all the steps. Check the open pull requests, tags and GitHub releases first and continue
from where the work stands. Never move or reuse a published tag.

## Prepare

1. Create `release/X.Y.Z` from an up-to-date `origin/main`.
2. Set the version in both places: `project(mla500 VERSION ...)` in `CMakeLists.txt` and the
   `--version` text in `src/main.mla`. The `cli_version` test fails if they differ. Build,
   and run the full `ctest` suite.
3. Commit with the [mla500-commit skill](../mla500-commit/SKILL.md), push, and open a pull
   request to `main`. Its body is the draft release notes: bulleted changes since the
   previous tag, then known limits.

## Publish

4. Confirm that the pull request is `MERGED`. Merge it yourself only when asked to, and only
   after CI passes. If it was closed without merging, stop and ask.
5. Record the full merge commit SHA on `origin/main` and wait for its **Build and Test** run
   to succeed.
6. Tag that SHA and push only the tag:

   ```sh
   git tag -a vX.Y.Z SHA -m "mla500 X.Y.Z"
   git push origin refs/tags/vX.Y.Z
   ```

7. Create the release from the reviewed notes:

   ```sh
   gh release create vX.Y.Z --verify-tag --title "mla500 X.Y.Z" --notes-file FILE
   ```

8. Report the version, tagged SHA, release URL and CI run.

Releases are source-only for now. Before attaching a binary, check `otool -L build/mla500`:
mlang links programs to Homebrew's OpenSSL by absolute path, so the executable does not start
on a Mac without it. Never attach a Kickstart ROM. Release notes follow the same rule as
commits: no mention of AI assistants.
