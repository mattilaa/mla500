---
name: mla500-bump-version
description: Set version.txt to the version of the next mla500 release after the present one has its release tag, through a pull request. Use after a release is published, or when the maintainer wants another version for the next release.
---

# Set the next version

`version.txt` holds the version of the next release, never of the last one. `src/version.mla`, which
`mla500 --version` prints, holds the same. Change them only with the script.

1. Fetch `origin/main` and create a branch `bump/next-version` from it.
2. Run the script:

   ```sh
   scripts/bump_version.sh             # X.Y.Z+1, the default after a release
   scripts/bump_version.sh minor       # X.Y+1.0; also major
   scripts/bump_version.sh 0.3.0       # change the plan before a release
   ```

   The first two need the tag of the present version on GitHub, and refuse otherwise. Do not work
   around that: the release is not finished.
3. Build, and run `ctest --test-dir build -L unit`. `cli_version` fails if the two files differ.
4. Commit only these two files with the [mla500-commit skill](../mla500-commit/SKILL.md), with a
   subject like `Set the next version to 0.1.1`.
5. Ask before pushing the branch and opening a pull request to `main`. Merging it with the
   [mla500-merge skill](../mla500-merge/SKILL.md) is a separate question. Report both versions.
