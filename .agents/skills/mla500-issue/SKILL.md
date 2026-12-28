---
name: mla500-issue
description: Create, resolve or decline GitHub issues of mla500, so that resolved ones reach their pull request and the release notes and declined ones do not. Use when the maintainer asks for an issue, wants to work on one, or decides not to do one.
---

# Issues

An issue ends in one of two ways, and GitHub's reason for closing it decides what follows:

| Outcome | Closed by | Reason | Release notes |
| --- | --- | --- | --- |
| resolved | merging a pull request with `Closes #N` | completed | listed, with `(#N)` |
| declined | `gh issue close N --reason "not planned"` | not planned | left out |

## Create

1. Look for an issue that covers it already: `gh issue list --state all --search "WORDS"`. If there
   is one, show it instead. A declined one may be reopened, if the maintainer says so.
2. Read the code, `README.md` and the release notes on the subject. Say what happens now from what
   you read, and mark what you propose as a proposal.
3. Write the issue. Leave out sections that would be empty:
   - Title: what will be possible or fixed, in the imperative, such as `Write to ADF disks`
   - `## Now`: what happens and why it is a limit. For a bug: the steps, what was expected, the
     output of `mla500 --version` and the options used
   - `## Wanted`: the result for the user, with the options and commands
   - `## Done when`: a `- [ ]` list of results that can be checked, including tests and the README
   - `## To decide`: questions for the maintainer, each with a recommendation
4. Create it with one label, `enhancement`, `bug` or `documentation`:

   ```sh
   gh issue create --title "TITLE" --label enhancement --body-file FILE
   ```

   A request to create an issue covers creating it. If you only noticed something yourself, show the
   text and ask first.
5. Report the number, the link and what is to decide.

Issues can be read by everyone with access to the repository. Leave out personal data, local paths,
Kickstart ROMs, disk images and links to them, and do not mention AI assistants.

## Resolve

1. Read the issue and its comments. Settle what is to decide with the maintainer first.
2. Work on a branch `issue-N-short-name` from `origin/main`, and commit with the
   [mla500-commit skill](../mla500-commit/SKILL.md).
3. Go through `Done when`. If something is left out, say so to the maintainer: either it is done
   too, or it goes to an issue of its own.
4. When the maintainer wants the pull request, end its description with a line `Closes #N`, one line
   for each issue. Use `Part of #N` if it does not finish the issue. Check the link:

   ```sh
   gh pr view NUMBER --json closingIssuesReferences --jq '.closingIssuesReferences[].number'
   ```

5. Merge with the [mla500-merge skill](../mla500-merge/SKILL.md). GitHub then closes the issue. Do not
   close it by hand as completed: without a merged pull request it is not in any release.

## Decline

Only the maintainer declines an issue. Ask for the reason if they gave none, then:

```sh
gh issue close N --reason "not planned" --comment "REASON"
```

If a pull request for it is open, ask what to do with that. Remove `Closes #N` from it if it stays.
