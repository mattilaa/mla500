---
name: mla500-release
description: Publish a prepared mla500 release - tag the tested commit and create the GitHub release with its notes and macOS .pkg. Use only when the maintainer explicitly asks to make or publish a release or patch, not after ordinary changes.
---

# Publish a release

1. Find the successful **Prepare Release** run, from the
   [mla500-prepare-release skill](../mla500-prepare-release/SKILL.md):

   ```sh
   gh run list --workflow prepare-release.yml --event workflow_dispatch --status success --limit 1 \
     --json databaseId,headSha,createdAt,url
   ```

   Its `headSha` should be the tip of `origin/main`. If `main` has moved, ask whether to prepare
   again or to publish without the newer changes. Without a run, prepare first.
2. Check `gh release list` and `git ls-remote --tags origin`. If the version is released, report it
   and stop.
3. **Ask the maintainer before publishing.** Show the version, the commit, the link to the run, the
   package and the full notes. Publishing cannot be taken back, so an earlier "make a release" is not
   enough: wait for a yes to exactly this.
4. Tag the tested commit and start the workflow, both with this script, and watch it:

   ```sh
   scripts/publish_release.sh RUN_ID
   gh run list --workflow release.yml --limit 1
   gh run watch RELEASE_RUN_ID --exit-status
   ```

   GitHub lets only the owner make tags, so the script does that with their login. The workflow checks
   the run, the tag and the package again and creates the release. If it fails, report why and ask
   before running the script again. Never make, move or delete the tag or the release in another way or by
   hand.
5. Verify that the tag points to `headSha`, and that the release has the notes, the `.pkg` and
   `SHA256SUMS.txt`:

   ```sh
   git ls-remote origin 'refs/tags/vX.Y.Z^{}'
   gh release view vX.Y.Z --json isDraft,isPrerelease,url,assets,body
   ```

6. Report the version, tagged SHA, release URL and package. The next step is the
   [mla500-bump-version skill](../mla500-bump-version/SKILL.md).

Never attach a Kickstart ROM or a disk image.
