---
name: mla500-merge
description: Merge an mla500 branch into main through its pull request once CI passes, without a version bump, tag or release. Use when the maintainer asks to merge a branch or pull request into main.
---

# Merge a branch into main

This only lands work on `main`. It never changes the version, creates a tag or publishes a
GitHub release: that is the [mla500-release skill](../mla500-release/SKILL.md), on request.

Merge only the branch the maintainer named, or the current branch if they said so.

1. Check that the working tree is clean and the branch is pushed. Commit intended changes with
   the [mla500-commit skill](../mla500-commit/SKILL.md); ask about any others.
2. Find the pull request with `gh pr view BRANCH`, or open one to `main` with a bulleted body.
   Update the description if later commits made it incomplete. If it finishes an issue, it needs a
   line `Closes #N`: see the [mla500-issue skill](../mla500-issue/SKILL.md).
3. Record the head SHA and wait for its **Build and Test** run to succeed:

   ```sh
   gh pr view NUMBER --json state,mergeable,headRefOid,statusCheckRollup
   gh pr checks NUMBER --watch --fail-fast
   ```

   If only documents changed, the run skips building and testing by itself and succeeds. That is fine.
   If CI fails, fix the cause on the branch and wait for the new run. Never merge with failing,
   missing or skipped checks. If there are conflicts, merge `origin/main` into the branch, run
   the full `ctest` suite and push.
4. Merge exactly the commit that was tested, keeping its individual commits:

   ```sh
   gh pr merge NUMBER --merge --admin --match-head-commit HEAD_SHA
   ```

   GitHub lets only the owner change `main`, so a pull request is `BLOCKED` even when CI has passed,
   and `--admin` uses the owner's right to merge it. It also skips GitHub's own checks. Use it only
   for a merge that the maintainer asked for, and only after step 3 has shown that CI succeeded on
   exactly HEAD_SHA and that the pull request is `MERGEABLE`. If the merge still fails, report the
   error; never change or switch off the rules of the repository to get it through.

5. Update the local `main` with `git switch main` and `git pull --ff-only`. Confirm that the
   pull request is `MERGED` and watch the **Build and Test** run on `main`.
6. Report the merge commit, the CI result and the issues that GitHub closed. Keep the branch unless asked to delete it, and start
   further work on a new branch from `main`.

Never push directly to `main` or force-push it. Merge messages follow the same rule as commits:
no mention of AI assistants.
