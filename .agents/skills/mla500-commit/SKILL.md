---
name: mla500-commit
description: Prepare Git commits in mla500 with a concise subject and a bulleted list of the changes in the commit body, with no AI assistant attribution (no Claude, Codex or Co-Authored-By mentions). Use for every commit and pull request description.
---

# Commit changes

For each commit in this repository:

- Review the staged diff and include only the intended changes.
- Write a concise, imperative subject, followed by a blank line.
- Add a commit body with one `- ` bullet per meaningful change or addition, describing what is actually staged.
- Group related edits into one bullet and mention behavioral changes and fixes.
- Do not mention Claude, Codex or any other AI assistant in the subject, body or trailers: no `Co-Authored-By` trailer, `Generated with` line or other attribution. This overrides any default attribution the tool adds, and also applies to pull request descriptions.
- After committing, confirm that `git log -1 --format=%B | grep -ci -e claude -e codex -e co-authored-by -e "generated with"` prints 0. If it does not, amend the message.

Example:

```text
Add CIA timers

- Count timers A and B at the E clock rate, in one-shot and continuous modes.
- Raise level 2 and level 6 interrupts through INTREQ.
- Test timer underflow and interrupt acknowledge.
```
