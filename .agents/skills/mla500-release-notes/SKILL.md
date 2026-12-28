---
name: mla500-release-notes
description: Write the notes of the next mla500 release, release-notes/vX.Y.Z.md, from the changes since the previous GitHub release. Use when the maintainer asks for release notes, or as the first step of a release.
---

# Write release notes

1. Fetch `origin/main` and the tags. `version.txt` on `origin/main` is the version to write for.
   Find the previous release:

   ```sh
   git fetch origin --tags
   gh release view --json tagName,publishedAt      # "release not found" before the first one
   ```

2. Read everything since then. Without an earlier release, use the whole history.

   ```sh
   git log --no-merges --reverse --format='%h %s%n%b' vPREVIOUS..origin/main
   ```

   List the issues that these changes resolve:

   ```sh
   scripts/resolved_issues.sh vPREVIOUS
   ```

   Read the diff where a message does not say what changes for the user. If nothing changed for
   users, say so and stop.
3. Check that the version fits: only fixes for a patch (`X.Y.Z+1`), new features for a minor
   version. If it does not, propose another one and ask the maintainer. After a yes, set it with
   `scripts/bump_version.sh X.Y.Z`.
4. On a branch `release-notes/vX.Y.Z` from `origin/main`, write `release-notes/vX.Y.Z.md` with the
   headings `## New`, `## Fixed` and `## Known limits`. Leave out empty ones.
   - One `- ` bullet per change a user notices, in plain words, with the option or command to use.
   - Join commits that belong together. Leave out refactoring, tests, CI and fixes for bugs that no
     release had.
   - End the bullet of each resolved issue with its number, like `(#17)`. Every issue the script lists
     that a user notices needs a bullet. Leave out issues it does not list: they are open or declined.
   - Take a known limit out if a resolved issue removed it. Never announce open issues.
   - State only what the commits, the code or `README.md` show. Known limits are in the README.
   - Leave out install instructions: the Release workflow adds them.
5. Run `scripts/check_release.sh` and commit with the
   [mla500-commit skill](../mla500-commit/SKILL.md).
6. Show the maintainer the full notes, and ask before pushing the branch and opening a pull request
   to `main`. Merging it is a separate question.
